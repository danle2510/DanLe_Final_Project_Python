-- =====================================================================
-- gold.fact_returns
-- Grain: 1 dong = 1 phieu tra hang
-- Khoa chinh: return_id
-- Luu y: 1 don co the bi tra nhieu lan (hop le, xem data_issues.md)
-- Can chay sau: fact_sales.sql
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS gold.fact_returns CASCADE;

CREATE TABLE gold.fact_returns AS
WITH original_orders AS (
    SELECT order_id, MIN(order_date) AS original_order_date
    FROM gold.fact_sales
    GROUP BY order_id
)
SELECT
    -- Khoa
    r.return_id,
    TO_CHAR(r.return_date, 'YYYYMMDD')::int     AS date_key,
    e.employee_sk,
    -- Ma goc
    r.return_date,
    r.original_order_id,
    o.original_order_date,
    r.return_date - o.original_order_date       AS days_to_return,
    r.customer_id,
    r.product_id,
    r.employee_id,
    -- Thuoc tinh
    r.region,
    r.province,
    r.return_reason,
    r.status,
    -- So do
    r.return_quantity,
    r.unit_price,
    r.return_amount,
    -- Truy vet
    r.batch_id
FROM silver.stg_returns r
LEFT JOIN original_orders o
       ON o.order_id = r.original_order_id
LEFT JOIN gold.dim_employees e
       ON e.employee_code = r.employee_id
      AND r.return_date BETWEEN e.effective_from AND e.effective_to;

ALTER TABLE gold.fact_returns ADD PRIMARY KEY (return_id);
ALTER TABLE gold.fact_returns
    ADD CONSTRAINT fk_fact_returns_date
    FOREIGN KEY (date_key) REFERENCES gold.dim_date (date_key);
ALTER TABLE gold.fact_returns
    ADD CONSTRAINT fk_fact_returns_employee
    FOREIGN KEY (employee_sk) REFERENCES gold.dim_employees (employee_sk);

CREATE INDEX ix_fact_returns_order   ON gold.fact_returns (original_order_id);
CREATE INDEX ix_fact_returns_product ON gold.fact_returns (product_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'so dong = stg_returns' AS test,
           ABS((SELECT COUNT(*) FROM silver.stg_returns)
             - (SELECT COUNT(*) FROM gold.fact_returns)) AS failures
    UNION ALL
    SELECT 'not_null: date_key', COUNT(*)
    FROM gold.fact_returns WHERE date_key IS NULL
    UNION ALL
    SELECT 'not_null: employee_sk', COUNT(*)
    FROM gold.fact_returns WHERE employee_sk IS NULL
    UNION ALL
    SELECT 'don goc co trong fact_sales', COUNT(*)
    FROM gold.fact_returns WHERE original_order_date IS NULL
    UNION ALL
    SELECT 'ngay tra >= ngay mua', COUNT(*)
    FROM gold.fact_returns WHERE days_to_return < 0
    UNION ALL
    SELECT 'tong so luong tra <= so luong da ban', COUNT(*)
    FROM (SELECT r.original_order_id, r.product_id, SUM(r.return_quantity) AS qty_returned
          FROM gold.fact_returns r
          GROUP BY r.original_order_id, r.product_id) x
    JOIN gold.fact_sales f
      ON f.order_id = x.original_order_id AND f.product_id = x.product_id
    WHERE x.qty_returned > f.quantity
    UNION ALL
    SELECT 'san pham co trong dim_products', COUNT(*)
    FROM gold.fact_returns r
    WHERE NOT EXISTS (SELECT 1 FROM gold.dim_products p WHERE p.product_id = r.product_id)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. XEM MAU =====
SELECT return_reason, COUNT(*) AS so_phieu, SUM(return_amount) AS gia_tri_tra,
       ROUND(AVG(days_to_return), 1) AS so_ngay_tb
FROM gold.fact_returns
GROUP BY return_reason
ORDER BY gia_tri_tra DESC;
