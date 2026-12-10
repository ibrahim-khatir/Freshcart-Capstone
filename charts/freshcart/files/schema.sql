-- Idempotent: safe to run on every install and upgrade.
CREATE TABLE IF NOT EXISTS products (
    id          SERIAL PRIMARY KEY,
    sku         TEXT UNIQUE NOT NULL,
    name        TEXT NOT NULL,
    price_cents INTEGER NOT NULL CHECK (price_cents >= 0)
);

CREATE TABLE IF NOT EXISTS orders (
    id          SERIAL PRIMARY KEY,
    product_id  INTEGER NOT NULL REFERENCES products(id),
    quantity    INTEGER NOT NULL CHECK (quantity > 0),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS report_runs (
    id      SERIAL PRIMARY KEY,
    ran_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO products (sku, name, price_cents) VALUES
    ('APL-001', 'Apples (1 kg)',        299),
    ('BRD-001', 'Sourdough bread',      450),
    ('MLK-001', 'Whole milk (1 L)',     149),
    ('EGG-012', 'Free-range eggs (12)', 389),
    ('TOM-001', 'Tomatoes (500 g)',     249)
ON CONFLICT (sku) DO NOTHING;
