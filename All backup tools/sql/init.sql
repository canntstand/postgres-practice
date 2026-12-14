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

CREATE INDEX IF NOT EXISTS idx_orders_user_id ON orders(user_id);

INSERT INTO users (email, full_name)
VALUES
    ('alice.01@example.com', 'Alice Smith 01'),
    ('bob.01@example.com', 'Bob Jones 01'),
    ('carol.01@example.com', 'Carol White 01'),
    ('alice.02@example.com', 'Alice Smith 02'),
    ('bob.02@example.com', 'Bob Jones 02'),
    ('carol.02@example.com', 'Carol White 02'),
    ('alice.03@example.com', 'Alice Smith 03'),
    ('bob.03@example.com', 'Bob Jones 03'),
    ('carol.03@example.com', 'Carol White 03'),
    ('alice.04@example.com', 'Alice Smith 04'),
    ('bob.04@example.com', 'Bob Jones 04'),
    ('carol.04@example.com', 'Carol White 04'),
    ('alice.05@example.com', 'Alice Smith 05'),
    ('bob.05@example.com', 'Bob Jones 05'),
    ('carol.05@example.com', 'Carol White 05'),
    ('alice.06@example.com', 'Alice Smith 06'),
    ('bob.06@example.com', 'Bob Jones 06'),
    ('carol.06@example.com', 'Carol White 06'),
    ('alice.07@example.com', 'Alice Smith 07'),
    ('bob.07@example.com', 'Bob Jones 07'),
    ('carol.07@example.com', 'Carol White 07'),
    ('alice.08@example.com', 'Alice Smith 08'),
    ('bob.08@example.com', 'Bob Jones 08'),
    ('carol.08@example.com', 'Carol White 08'),
    ('alice.09@example.com', 'Alice Smith 09'),
    ('bob.09@example.com', 'Bob Jones 09'),
    ('carol.09@example.com', 'Carol White 09'),
    ('alice.10@example.com', 'Alice Smith 10'),
    ('bob.10@example.com', 'Bob Jones 10'),
    ('carol.10@example.com', 'Carol White 10')
RETURNING id, email;

INSERT INTO products (name, price)
VALUES
    ('Keyboard 01', 4500),
    ('Mouse 01', 2200),
    ('Monitor 01', 19000),
    ('Keyboard 02', 4600),
    ('Mouse 02', 2300),
    ('Monitor 02', 19500),
    ('Keyboard 03', 4700),
    ('Mouse 03', 2400),
    ('Monitor 03', 20000),
    ('Keyboard 04', 4800),
    ('Mouse 04', 2500),
    ('Monitor 04', 20500),
    ('Keyboard 05', 4900),
    ('Mouse 05', 2600),
    ('Monitor 05', 21000),
    ('Keyboard 06', 5000),
    ('Mouse 06', 2700),
    ('Monitor 06', 21500),
    ('Keyboard 07', 5100),
    ('Mouse 07', 2800),
    ('Monitor 07', 22000),
    ('Keyboard 08', 5200),
    ('Mouse 08', 2900),
    ('Monitor 08', 22500),
    ('Keyboard 09', 5300),
    ('Mouse 09', 3000),
    ('Monitor 09', 23000),
    ('Keyboard 10', 5400),
    ('Mouse 10', 3100),
    ('Monitor 10', 23500);

INSERT INTO orders (user_id, cost)
VALUES
    (1, 6700),
    (1, 19000),
    (2, 4500),
    (3, 25700),
    (4, 6900),
    (5, 19500),
    (6, 4600),
    (7, 26400),
    (8, 7100),
    (9, 20000),
    (10, 4700),
    (11, 27100),
    (12, 7300),
    (13, 20500),
    (14, 4800),
    (15, 27800),
    (16, 7500),
    (17, 21000),
    (18, 4900),
    (19, 28500),
    (20, 7700),
    (21, 21500),
    (22, 5000),
    (23, 29200),
    (24, 7900),
    (25, 22000),
    (26, 5100),
    (27, 29900),
    (28, 8100),
    (29, 22500);