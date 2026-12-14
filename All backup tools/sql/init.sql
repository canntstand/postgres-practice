CREATE TABLE IF NOT EXISTS users (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    full_name TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS orders (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    cost INTEGER NOT NULL CHECK (cost >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS products (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name TEXT NOT NULL,
    price INTEGER NOT NULL CHECK (price >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS order_items (
    order_id BIGINT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id BIGINT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price INTEGER NOT NULL CHECK (unit_price >= 0),
    PRIMARY KEY (order_id, product_id)
);

CREATE INDEX IF NOT EXISTS idx_orders_user_id ON orders(user_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product_id ON order_items(product_id);

INSERT INTO users (email, full_name, is_active)
SELECT
    format('user_%s@example.com', g),
    format('User %s', g),
    (g % 10 != 0)
FROM generate_series(1, 10000) AS g
ON CONFLICT (email) DO NOTHING;

INSERT INTO products (name, price)
SELECT
    format('Product %s', g),
    1000 + g
FROM generate_series(1, 10000) AS g;

INSERT INTO orders (user_id, cost)
SELECT
    g,
    500 + g
FROM generate_series(1, 10000) AS g;

INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT
    g,
    1 + (g % 10000),
    1 + (g % 5),
    500 + (g % 10000)
FROM generate_series(1, 10000) AS g
ON CONFLICT (order_id, product_id) DO NOTHING;

UPDATE orders o
SET cost = sub.total_cost
FROM (
    SELECT
        order_id,
        SUM(quantity * unit_price)::INTEGER AS total_cost
    FROM order_items
    GROUP BY order_id
) AS sub
WHERE o.id = sub.order_id;