"""FreshCart API - deliberately tiny. The point of this repo is the platform, not the code."""
import json
import logging
import os

import psycopg
from flask import Flask, jsonify, request
from psycopg.rows import dict_row

APP_VERSION = os.getenv("APP_VERSION", "dev")
# Used to build a deliberately broken release for rollback drills (readiness never succeeds).
BREAK_READINESS = os.getenv("BREAK_READINESS", "false").lower() == "true"
LOG_LEVEL = os.getenv("LOG_LEVEL", "info").upper()
FEATURE_FLAG_FILE = os.getenv("FEATURE_FLAG_FILE", "/etc/freshcart/features.json")

logging.basicConfig(level=LOG_LEVEL, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("freshcart-api")

app = Flask(__name__)


def db_connect():
    # Connection details come from env vars (ConfigMap + Secret), never from the image.
    return psycopg.connect(
        host=os.environ["DB_HOST"],
        port=int(os.getenv("DB_PORT", "5432")),
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        connect_timeout=2,
        row_factory=dict_row,
    )


def read_features():
    # Read on every request so you can watch a ConfigMap update reach a running pod (~60s).
    try:
        with open(FEATURE_FLAG_FILE, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError) as exc:
        log.warning("could not read feature flags: %s", exc)
        return {}


@app.get("/healthz")
def healthz():
    # Liveness: "is the process alive?" Never check the DB here, or a DB outage
    # would make Kubernetes restart every healthy API pod.
    return jsonify(status="ok")


@app.get("/readyz")
def readyz():
    # Readiness: "should I receive traffic?" Checks the DB.
    if BREAK_READINESS:
        return jsonify(status="broken on purpose", version=APP_VERSION), 503
    try:
        with db_connect() as conn:
            conn.execute("SELECT 1")
        return jsonify(status="ready")
    except Exception as exc:  # noqa: BLE001
        log.warning("not ready: %s", exc)
        return jsonify(status="db unreachable"), 503


@app.get("/api/info")
def info():
    return jsonify(
        pod=os.getenv("POD_NAME", "unknown"),
        node=os.getenv("NODE_NAME", "unknown"),
        version=APP_VERSION,
        log_level=LOG_LEVEL.lower(),
        welcome=os.getenv("WELCOME_MESSAGE", ""),
        features=read_features(),
    )


@app.get("/api/products")
def products():
    with db_connect() as conn:
        rows = conn.execute("SELECT id, sku, name, price_cents FROM products ORDER BY id").fetchall()
    return jsonify(rows)


@app.get("/api/orders")
def list_orders():
    with db_connect() as conn:
        rows = conn.execute(
            """SELECT o.id, o.quantity, o.created_at, p.name AS product
               FROM orders o JOIN products p ON p.id = o.product_id
               ORDER BY o.id DESC LIMIT 50"""
        ).fetchall()
    return jsonify(rows)


@app.post("/api/orders")
def create_order():
    body = request.get_json(silent=True) or {}
    try:
        product_id = int(body["product_id"])
        quantity = int(body.get("quantity", 1))
        if quantity < 1:
            raise ValueError
    except (KeyError, TypeError, ValueError):
        return jsonify(error="product_id (int) and quantity (>=1) are required"), 400
    with db_connect() as conn:
        row = conn.execute(
            "INSERT INTO orders (product_id, quantity) VALUES (%s, %s) RETURNING id, created_at",
            (product_id, quantity),
        ).fetchone()
    log.info("order %s created", row["id"])
    return jsonify(row), 201
