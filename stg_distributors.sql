-- =====================================================================
-- Model: silver.stg_distributors
-- Nguon: bronze.distributor_master
-- Khoa chinh: distributor_id
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_distributors;

CREATE TABLE silver.stg_distributors AS
WITH cleaned AS (
    SELECT
        silver.clean_text(distributor_id)          AS distributor_id,
        silver.clean_text(distributor_name)        AS distributor_name,
        silver.clean_text(tier)                    AS tier,
        silver.clean_text(channel)                 AS channel,
        silver.clean_text(province)                AS province,
        silver.clean_text(region)                  AS region,
        silver.clean_text(contact_person)          AS contact_person,
        silver.clean_text(phone)                   AS phone,
        LOWER(silver.clean_text(email))            AS email,
        silver.clean_text(tax_code)                AS tax_code,
        silver.to_date(join_date)                  AS join_date,
        silver.to_num(credit_limit)                AS credit_limit,
        silver.clean_text(status)                  AS status,
        silver.clean_text(assigned_supervisor_id)  AS assigned_supervisor_id,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.distributor_master
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY distributor_id ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE distributor_id IS NOT NULL
)
SELECT
    distributor_id, distributor_name, tier, channel, province, region,
    contact_person, phone, email, tax_code, join_date, credit_limit,
    status, assigned_supervisor_id,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_distributors ADD PRIMARY KEY (distributor_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: distributor_id' AS test, COUNT(*) AS failures
    FROM silver.stg_distributors WHERE distributor_id IS NULL
    UNION ALL
    SELECT 'unique: distributor_id', COUNT(*)
    FROM (SELECT distributor_id FROM silver.stg_distributors
          GROUP BY distributor_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'not_null: distributor_name', COUNT(*)
    FROM silver.stg_distributors WHERE distributor_name IS NULL
    UNION ALL
    SELECT 'credit_limit >= 0', COUNT(*)
    FROM silver.stg_distributors WHERE credit_limit < 0
    UNION ALL
    SELECT 'join_date khong o tuong lai', COUNT(*)
    FROM silver.stg_distributors WHERE join_date > CURRENT_DATE
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.distributor_master)
         - (SELECT COUNT(*) FROM silver.stg_distributors)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
