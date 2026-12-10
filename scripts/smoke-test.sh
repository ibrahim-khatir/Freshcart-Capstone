#!/usr/bin/env bash
# Quick end-to-end check through the ingress, like a user would hit it.
set -euo pipefail
URL="${URL:-http://localhost:8080}"

echo "--> GET /api/info";     curl -fsS "$URL/api/info"; echo
echo "--> GET /api/products"; curl -fsS "$URL/api/products" | head -c 300; echo
echo "--> POST /api/orders";  curl -fsS -X POST -H 'Content-Type: application/json' \
                                -d '{"product_id": 1, "quantity": 2}' "$URL/api/orders"; echo
echo "--> GET / (web)";       curl -fsS -o /dev/null -w "HTTP %{http_code}\n" "$URL/"
echo "smoke test passed"
