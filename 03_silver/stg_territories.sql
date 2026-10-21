-- =====================================================================
-- Model: silver.stg_territories
-- Nguon: bronze.territory_mapping
-- Khoa chinh: territory_id
-- Luu y: chi 1,843 / 2,000 khach hang co territory (xem data_issues.md)
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_territories;

CREATE TABLE silver.stg_territories AS
WITH cleaned AS (
    SELECT
        silver.clean_text(territory_id)   AS territory_id,
        silver.clean_text(employee_id)    AS employee_id,
        silver.clean_text(customer_id)    AS customer_id,
        silver.clean_text(region)         AS region,
        silver.clean_text(team)           AS team,
        silver.to_date(effective_date)    AS effective_date,
        silver.to_date(expiry_date)       AS expiry_date,
        silver.clean_text(version)        AS version,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.territory_mapping
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY territory_id ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE territory_id IS NOT NULL
)
SELECT
    territory_id, employee_id, customer_id, region, team,
    effective_date, expiry_date, version,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_territories ADD PRIMARY KEY (territory_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: territory_id' AS test, COUNT(*) AS failures
    FROM silver.stg_territories WHERE territory_id IS NULL
    UNION ALL
    SELECT 'unique: territory_id', COUNT(*)
    FROM (SELECT territory_id FROM silver.stg_territories
          GROUP BY territory_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'not_null: customer_id', COUNT(*)
    FROM silver.stg_territories WHERE customer_id IS NULL
    UNION ALL
    SELECT 'not_null: employee_id', COUNT(*)
    FROM silver.stg_territories WHERE employee_id IS NULL
    UNION ALL
    SELECT 'effective_date <= expiry_date', COUNT(*)
    FROM silver.stg_territories WHERE effective_date > expiry_date
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.territory_mapping)
         - (SELECT COUNT(*) FROM silver.stg_territories)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
