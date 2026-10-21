-- =====================================================================
-- Model: silver.stg_promotions
-- Nguon: bronze.promotion_program
-- Khoa chinh: promotion_id
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_promotions;

CREATE TABLE silver.stg_promotions AS
WITH cleaned AS (
    SELECT
        silver.clean_text(promotion_id)                AS promotion_id,
        silver.clean_text(promotion_name)              AS promotion_name,
        silver.clean_text(promotion_type)              AS promotion_type,
        silver.clean_text(target_channel)              AS target_channel,
        silver.clean_text(target_region)               AS target_region,
        silver.to_date(start_date)                     AS start_date,
        silver.to_date(end_date)                       AS end_date,
        silver.clean_text(applicable_products)         AS applicable_products,
        silver.to_num(discount_pct)                    AS discount_pct,
        silver.to_num(min_order_quantity)::integer     AS min_order_quantity,
        silver.to_num(budget_vnd)                      AS budget_vnd,
        silver.to_num(actual_cost_vnd)                 AS actual_cost_vnd,
        silver.clean_text(status)                      AS status,
        silver.clean_text(created_by)                  AS created_by,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.promotion_program
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY promotion_id ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE promotion_id IS NOT NULL
)
SELECT
    promotion_id, promotion_name, promotion_type, target_channel, target_region,
    start_date, end_date, applicable_products, discount_pct, min_order_quantity,
    budget_vnd, actual_cost_vnd, status, created_by,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_promotions ADD PRIMARY KEY (promotion_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: promotion_id' AS test, COUNT(*) AS failures
    FROM silver.stg_promotions WHERE promotion_id IS NULL
    UNION ALL
    SELECT 'unique: promotion_id', COUNT(*)
    FROM (SELECT promotion_id FROM silver.stg_promotions
          GROUP BY promotion_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'not_null: start_date', COUNT(*)
    FROM silver.stg_promotions WHERE start_date IS NULL
    UNION ALL
    SELECT 'start_date <= end_date', COUNT(*)
    FROM silver.stg_promotions WHERE start_date > end_date
    UNION ALL
    SELECT 'discount_pct >= 0', COUNT(*)
    FROM silver.stg_promotions WHERE discount_pct < 0
    UNION ALL
    SELECT 'budget_vnd >= 0', COUNT(*)
    FROM silver.stg_promotions WHERE budget_vnd < 0
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.promotion_program)
         - (SELECT COUNT(*) FROM silver.stg_promotions)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
