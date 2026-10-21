-- =====================================================================
-- Model: silver.stg_customers
-- Nguon: bronze.customer_master
-- Khoa chinh: customer_id
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_customers;

CREATE TABLE silver.stg_customers AS
WITH cleaned AS (
    SELECT
        silver.clean_text(customer_id)    AS customer_id,
        silver.clean_text(customer_name)  AS customer_name,
        silver.clean_text(customer_type)  AS customer_type,
        silver.clean_text(channel)        AS channel,
        silver.clean_text(province)       AS province,
        silver.clean_text(region)         AS region,
        silver.clean_text(address)        AS address,
        silver.clean_text(phone)          AS phone,      -- giu dang chu de khong mat so 0 dau
        silver.clean_text(tax_code)       AS tax_code,   -- giu dang chu
        silver.to_date(join_date)         AS join_date,
        silver.to_num(credit_limit)       AS credit_limit,
        silver.clean_text(status)         AS status,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.customer_master
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE customer_id IS NOT NULL
)
SELECT
    customer_id, customer_name, customer_type, channel,
    province, region, address, phone, tax_code,
    join_date, credit_limit, status,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_customers ADD PRIMARY KEY (customer_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: customer_id' AS test, COUNT(*) AS failures
    FROM silver.stg_customers WHERE customer_id IS NULL
    UNION ALL
    SELECT 'unique: customer_id', COUNT(*)
    FROM (SELECT customer_id FROM silver.stg_customers
          GROUP BY customer_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'not_null: customer_name', COUNT(*)
    FROM silver.stg_customers WHERE customer_name IS NULL
    UNION ALL
    SELECT 'credit_limit >= 0', COUNT(*)
    FROM silver.stg_customers WHERE credit_limit < 0
    UNION ALL
    SELECT 'join_date khong o tuong lai', COUNT(*)
    FROM silver.stg_customers WHERE join_date > CURRENT_DATE
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.customer_master)
         - (SELECT COUNT(*) FROM silver.stg_customers)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
