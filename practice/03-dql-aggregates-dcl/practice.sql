CREATE SCHEMA p18_practice;

CREATE TABLE p18_practice.customers (
  customer_id integer PRIMARY KEY,
  name text NOT NULL,
  city text NOT NULL,
  email text
);
CREATE TABLE p18_practice.products (
  product_id integer PRIMARY KEY,
  title text NOT NULL,
  category text NOT NULL,
  list_price numeric(10,2) NOT NULL CHECK (list_price >= 0)
);
CREATE TABLE p18_practice.orders (
  order_id integer PRIMARY KEY,
  customer_id integer NOT NULL REFERENCES p18_practice.customers(customer_id),
  order_date date NOT NULL,
  status text NOT NULL CHECK (status IN ('paid', 'new', 'cancelled'))
);
CREATE TABLE p18_practice.order_items (
  order_id integer REFERENCES p18_practice.orders(order_id),
  product_id integer REFERENCES p18_practice.products(product_id),
  quantity integer NOT NULL CHECK (quantity > 0),
  sale_price numeric(10,2) NOT NULL CHECK (sale_price >= 0),
  PRIMARY KEY (order_id, product_id)
);

INSERT INTO p18_practice.customers VALUES
(1, 'Ирина', 'Санкт-Петербург', 'irina@example.test'),
(2, 'Павел', 'Москва', NULL),
(3, 'Ольга', 'Санкт-Петербург', 'olga@example.test'),
(4, 'Антон', 'Казань', NULL),
(5, 'Мария', 'Москва', 'maria@example.test');

INSERT INTO p18_practice.products VALUES
(101, 'Ноутбук', 'Компьютеры', 50000),
(102, 'Мышь', 'Аксессуары', 1500),
(103, 'Клавиатура', 'Аксессуары', 3000),
(104, 'Монитор', 'Компьютеры', 15000),
(105, 'Кабель', 'Аксессуары', 500);

INSERT INTO p18_practice.orders VALUES
(1001, 1, '2026-12-01', 'paid'),
(1002, 2, '2026-12-02', 'paid'),
(1003, 1, '2026-12-03', 'paid'),
(1004, 3, '2026-12-04', 'new'),
(1005, 4, '2026-12-05', 'cancelled'),
(1006, 2, '2026-12-06', 'paid');

INSERT INTO p18_practice.order_items VALUES
(1001, 101, 1, 48000), (1001, 102, 2, 1400),
(1002, 103, 1, 2900),  (1003, 102, 1, 1500),
(1003, 104, 1, 14500), (1004, 103, 2, 3000),
(1005, 101, 1, 50000), (1006, 102, 3, 1300),
(1006, 103, 1, 2800);

-- ================= БЛОК 1. DQL =================

-- 1.1. Фильтрация товаров
SELECT product_id, title, list_price
FROM p18_practice.products
WHERE category = 'Аксессуары'
  AND list_price BETWEEN 1000 AND 3000
ORDER BY list_price, product_id;

-- 1.2. Поиск по имени и городу
SELECT customer_id, name, city
FROM p18_practice.customers
WHERE city IN ('Москва', 'Санкт-Петербург')
  AND name ILIKE '%а%'
ORDER BY customer_id;

-- 1.3. Отсутствующие контакты
SELECT customer_id, name,
       COALESCE(email, 'Не указан') AS email_display
FROM p18_practice.customers
WHERE email IS NULL
ORDER BY customer_id;

-- 1.4. Классификация цены
SELECT product_id, title,
       CASE
           WHEN list_price >= 15000 THEN 'Дорогой'
           WHEN list_price >= 3000  THEN 'Средний'
           ELSE 'Бюджетный'
       END AS price_group
FROM p18_practice.products
ORDER BY product_id;

-- 1.5. Вторая страница каталога
SELECT product_id, title, list_price
FROM p18_practice.products
ORDER BY list_price DESC, product_id
LIMIT 2 OFFSET 2;


-- ================= БЛОК 2. АГРЕГАТЫ =================

-- 2.1. Общая статистика заказов
SELECT COUNT(*)                    AS order_count,
       COUNT(DISTINCT customer_id) AS customer_count,
       MIN(order_date)             AS first_order,
       MAX(order_date)             AS last_order
FROM p18_practice.orders;

-- 2.2. Выручка по оплаченным заказам
SELECT o.order_id,
       SUM(oi.quantity * oi.sale_price) AS revenue
FROM p18_practice.orders o
JOIN p18_practice.order_items oi ON oi.order_id = o.order_id
WHERE o.status = 'paid'
GROUP BY o.order_id
ORDER BY o.order_id;

-- 2.3. Активные покупатели
SELECT c.customer_id, c.name,
       COUNT(*) AS paid_count
FROM p18_practice.customers c
JOIN p18_practice.orders o ON o.customer_id = c.customer_id
WHERE o.status = 'paid'
GROUP BY c.customer_id, c.name
HAVING COUNT(*) >= 2
ORDER BY c.customer_id;

-- 2.4. Товары, включая непроданные
SELECT p.product_id, p.title,
       COALESCE(SUM(CASE WHEN o.status = 'paid'
                         THEN oi.quantity ELSE 0 END), 0) AS units_sold,
       COALESCE(SUM(CASE WHEN o.status = 'paid'
                         THEN oi.quantity * oi.sale_price ELSE 0 END), 0) AS revenue
FROM p18_practice.products p
LEFT JOIN p18_practice.order_items oi ON oi.product_id = p.product_id
LEFT JOIN p18_practice.orders o       ON o.order_id = oi.order_id
GROUP BY p.product_id, p.title
ORDER BY p.product_id;

-- ================= БЛОК 3. DCL =================
-- 3.1
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'p18_analyst') THEN
    CREATE ROLE p18_analyst NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'p18_manager') THEN
    CREATE ROLE p18_manager NOLOGIN;
  END IF;
END $$;

REVOKE ALL ON SCHEMA p18_practice FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA p18_practice FROM PUBLIC;

GRANT USAGE ON SCHEMA p18_practice TO p18_analyst, p18_manager;
GRANT SELECT ON ALL TABLES IN SCHEMA p18_practice TO p18_analyst, p18_manager;
GRANT INSERT, UPDATE ON p18_practice.orders, p18_practice.order_items TO p18_manager;

-- 3.2 проверки (ошибки ловятся, выводятся в "Сообщения")
DO $$
DECLARE n int;
BEGIN
  -- аналитик: SELECT разрешён
  SET LOCAL ROLE p18_analyst;
  SELECT COUNT(*) INTO n FROM p18_practice.orders;
  RAISE NOTICE 'analyst SELECT orders: OK, строк = %', n;

  -- аналитик: UPDATE запрещён
  BEGIN
    UPDATE p18_practice.orders SET status = status WHERE order_id = 1001;
    RAISE NOTICE 'analyst UPDATE orders: разрешено (ошибка!)';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'analyst UPDATE orders: запрещено, SQLSTATE %', SQLSTATE;
  END;
  RESET ROLE;

  -- менеджер: UPDATE orders разрешён
  SET LOCAL ROLE p18_manager;
  UPDATE p18_practice.orders SET status = status WHERE order_id = 1001;
  GET DIAGNOSTICS n = ROW_COUNT;
  RAISE NOTICE 'manager UPDATE orders: OK, UPDATE %', n;

  -- менеджер: UPDATE products запрещён
  BEGIN
    UPDATE p18_practice.products SET list_price = list_price WHERE product_id = 101;
    RAISE NOTICE 'manager UPDATE products: разрешено (ошибка!)';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'manager UPDATE products: запрещено, SQLSTATE %', SQLSTATE;
  END;
  RESET ROLE;
END $$;

-- 3.2 has_table_privilege (до REVOKE)
SELECT 'p18_analyst / orders' AS role_object,
       has_table_privilege('p18_analyst', 'p18_practice.orders', 'SELECT') AS can_select,
       has_table_privilege('p18_analyst', 'p18_practice.orders', 'INSERT') AS can_insert,
       has_table_privilege('p18_analyst', 'p18_practice.orders', 'UPDATE') AS can_update,
       has_table_privilege('p18_analyst', 'p18_practice.orders', 'DELETE') AS can_delete
UNION ALL
SELECT 'p18_manager / orders',
       has_table_privilege('p18_manager', 'p18_practice.orders', 'SELECT'),
       has_table_privilege('p18_manager', 'p18_practice.orders', 'INSERT'),
       has_table_privilege('p18_manager', 'p18_practice.orders', 'UPDATE'),
       has_table_privilege('p18_manager', 'p18_practice.orders', 'DELETE')
UNION ALL
SELECT 'p18_manager / products',
       has_table_privilege('p18_manager', 'p18_practice.products', 'SELECT'),
       has_table_privilege('p18_manager', 'p18_practice.products', 'INSERT'),
       has_table_privilege('p18_manager', 'p18_practice.products', 'UPDATE'),
       has_table_privilege('p18_manager', 'p18_practice.products', 'DELETE');

-- 3.3
REVOKE UPDATE ON p18_practice.orders FROM p18_manager;

SELECT has_table_privilege('p18_manager', 'p18_practice.orders', 'SELECT') AS can_read,
       has_table_privilege('p18_manager', 'p18_practice.orders', 'INSERT') AS can_insert,
       has_table_privilege('p18_manager', 'p18_practice.orders', 'UPDATE') AS can_update,
       has_table_privilege('p18_manager', 'p18_practice.orders', 'DELETE') AS can_delete;
