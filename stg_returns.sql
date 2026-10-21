-- =====================================================================
-- Model: silver.stg_returns
-- Nguon: bronze.return_transactions
-- Khoa chinh: return_id
-- Luu y: 1 don hang co the bi tra nhieu lan (hop le, xem data_issues.md)
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_returns;

CREATE TABLE silver.stg_returns AS
WITH cleaned AS (
    SELECT
        silver.clean_text(return_id)              AS return_id,
        silver.clean_text(original_order_id)      AS original_order_id,
        silver.to_date(return_date)               AS return_date,
        silver.clean_text(customer_id)            AS customer_id,
        silver.clean_text(employee_id)            AS employee_id,
        silver.clean_text(product_id)             AS product_id,
        silver.clean_text(region)                 AS region,
        silver.clean_text(province)               AS province,
        silver.to_num(return_quantity)::integer   AS return_quantity,
        silver.to_num(unit_price)                 AS unit_price,
        silver.to_num(return_amount)              AS return_amount,
        silver.clean_text(return_reason)          AS return_reason,
        silver.clean_text(status)                 AS status,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.return_transactions
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY return_id ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE return_id   IS NOT NULL
      AND return_date IS NOT NULL
)
SELECT
    return_id,
    original_order_id,
    return_date,
    EXTRACT(YEAR  FROM return_date)::int AS return_year,
    EXTRACT(MONTH FROM return_date)::int AS return_month,
    customer_id, employee_id, product_id, region, province,
    return_quantity, unit_price, return_amount, return_reason, status,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_returns ADD PRIMARY KEY (return_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: return_id' AS test, COUNT(*) AS failures
    FROM silver.stg_returns WHERE return_id IS NULL
    UNION ALL
    SELECT 'unique: return_id', COUNT(*)
    FROM (SELECT return_id FROM silver.stg_returns
          GROUP BY return_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'not_null: original_order_id', COUNT(*)
    FROM silver.stg_returns WHERE original_order_id IS NULL
    UNION ALL
    SELECT 'not_null: return_date', COUNT(*)
    FROM silver.stg_returns WHERE return_date IS NULL
    UNION ALL
    SELECT 'return_quantity > 0', COUNT(*)
    FROM silver.stg_returns WHERE return_quantity IS NULL OR return_quantity <= 0
    UNION ALL
    SELECT 'return_amount >= 0', COUNT(*)
    FROM silver.stg_returns WHERE return_amount < 0
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.return_transactions)
         - (SELECT COUNT(*) FROM silver.stg_returns)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
