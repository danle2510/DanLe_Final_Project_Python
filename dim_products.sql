-- =====================================================================
-- gold.dim_products  (SCD Type 1)
-- Nguon: silver.stg_products
-- Them: bien loi nhuan don vi va % margin
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS gold.dim_products CASCADE;

CREATE TABLE gold.dim_products AS
SELECT
    ROW_NUMBER() OVER (ORDER BY p.product_id)::int                     AS product_sk,
    p.product_id,
    p.product_name,
    p.category,
    p.sub_category,
    p.unit,
    p.unit_price,
    p.cost_price,
    p.unit_price - p.cost_price                                        AS unit_margin,
    ROUND(100.0 * (p.unit_price - p.cost_price) / NULLIF(p.unit_price, 0), 2) AS margin_pct,
    p.weight_gram,
    p.status,
    p.launch_date,
    EXISTS (SELECT 1 FROM gold.fact_sales f WHERE f.product_id = p.product_id) AS has_sales,
    CURRENT_TIMESTAMP                                                  AS updated_at
FROM silver.stg_products p;

ALTER TABLE gold.dim_products ADD PRIMARY KEY (product_sk);
CREATE UNIQUE INDEX ux_dim_products_id ON gold.dim_products (product_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'so dong = stg_products' AS test,
           ABS((SELECT COUNT(*) FROM silver.stg_products)
             - (SELECT COUNT(*) FROM gold.dim_products)) AS failures
    UNION ALL
    SELECT 'unique: product_id', COUNT(*) - COUNT(DISTINCT product_id)
    FROM gold.dim_products
    UNION ALL
    SELECT 'not_null: category', COUNT(*)
    FROM gold.dim_products WHERE category IS NULL
    UNION ALL
    SELECT 'margin_pct trong khoang 0-100', COUNT(*)
    FROM gold.dim_products WHERE margin_pct < 0 OR margin_pct > 100
    UNION ALL
    SELECT 'moi san pham trong fact_sales co trong dim', COUNT(DISTINCT f.product_id)
    FROM gold.fact_sales f
    WHERE NOT EXISTS (SELECT 1 FROM gold.dim_products d WHERE d.product_id = f.product_id)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. XEM MAU =====
SELECT category, COUNT(*) AS so_sp, ROUND(AVG(margin_pct), 2) AS margin_tb,
       COUNT(*) FILTER (WHERE NOT has_sales) AS chua_ban
FROM gold.dim_products
GROUP BY category
ORDER BY category;
