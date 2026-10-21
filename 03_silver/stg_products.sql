-- =====================================================================
-- Model: silver.stg_products
-- Nguon: bronze.product_master
-- Khoa chinh: product_id
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_products;

CREATE TABLE silver.stg_products AS
WITH cleaned AS (
    SELECT
        silver.clean_text(product_id)    AS product_id,
        silver.clean_text(product_name)  AS product_name,
        silver.clean_text(category)      AS category,
        silver.clean_text(sub_category)  AS sub_category,
        silver.clean_text(unit)          AS unit,
        silver.to_num(unit_price)        AS unit_price,
        silver.to_num(cost_price)        AS cost_price,
        silver.to_num(weight_gram)       AS weight_gram,
        silver.clean_text(status)        AS status,
        silver.to_date(launch_date)      AS launch_date,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.product_master
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE product_id IS NOT NULL
)
SELECT
    product_id, product_name, category, sub_category, unit,
    unit_price, cost_price, weight_gram, status, launch_date,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_products ADD PRIMARY KEY (product_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: product_id' AS test, COUNT(*) AS failures
    FROM silver.stg_products WHERE product_id IS NULL
    UNION ALL
    SELECT 'unique: product_id', COUNT(*)
    FROM (SELECT product_id FROM silver.stg_products
          GROUP BY product_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'not_null: product_name', COUNT(*)
    FROM silver.stg_products WHERE product_name IS NULL
    UNION ALL
    SELECT 'unit_price > 0', COUNT(*)
    FROM silver.stg_products WHERE unit_price IS NULL OR unit_price <= 0
    UNION ALL
    SELECT 'cost_price >= 0', COUNT(*)
    FROM silver.stg_products WHERE cost_price < 0
    UNION ALL
    SELECT 'cost_price <= unit_price', COUNT(*)
    FROM silver.stg_products WHERE cost_price > unit_price
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.product_master)
         - (SELECT COUNT(*) FROM silver.stg_products)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
