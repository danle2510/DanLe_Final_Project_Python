-- =====================================================================
-- Model: silver.stg_employees
-- Nguon: bronze.employee_master
-- Khoa chinh: employee_id
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_employees;

CREATE TABLE silver.stg_employees AS
WITH cleaned AS (
    SELECT
        silver.clean_text(employee_id)        AS employee_id,
        silver.clean_text(full_name)          AS full_name,
        silver.clean_text(gender)             AS gender,
        silver.to_date(date_of_birth)         AS date_of_birth,
        silver.to_date(join_date)             AS join_date,
        silver.clean_text(position)           AS position,
        silver.clean_text(region)             AS region,
        silver.clean_text(team)               AS team,
        LOWER(silver.clean_text(email))       AS email,
        silver.clean_text(phone)              AS phone,
        silver.clean_text(status)             AS status,
        silver.clean_text(version)            AS version,
        silver.to_date(effective_date)        AS effective_date,
        silver.to_date(resign_date)           AS resign_date,
        silver.clean_text(transfer_note)      AS transfer_note,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.employee_master
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY employee_id
                              ORDER BY effective_date DESC NULLS LAST, ingested_at DESC) AS rn
    FROM cleaned
    WHERE employee_id IS NOT NULL
)
SELECT
    employee_id, full_name, gender, date_of_birth, join_date,
    position, region, team, email, phone, status,
    version, effective_date, resign_date, transfer_note,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_employees ADD PRIMARY KEY (employee_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: employee_id' AS test, COUNT(*) AS failures
    FROM silver.stg_employees WHERE employee_id IS NULL
    UNION ALL
    SELECT 'unique: employee_id', COUNT(*)
    FROM (SELECT employee_id FROM silver.stg_employees
          GROUP BY employee_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'not_null: full_name', COUNT(*)
    FROM silver.stg_employees WHERE full_name IS NULL
    UNION ALL
    SELECT 'resign_date >= join_date', COUNT(*)
    FROM silver.stg_employees WHERE resign_date < join_date
    UNION ALL
    SELECT 'join_date sau date_of_birth', COUNT(*)
    FROM silver.stg_employees WHERE join_date <= date_of_birth
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.employee_master)
         - (SELECT COUNT(*) FROM silver.stg_employees)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
