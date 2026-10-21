-- =====================================================================
-- Model: silver.stg_sales_targets
-- Nguon: raw.sales_target_versions (2 phien ban v1, v2)
-- Khoa chinh: (plan_version, employee_id, year, month)
-- Luu y: giu CA HAI phien ban o day; viec chon phien ban dung cho tung
--        thang se lam o Task 2.3.
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_sales_targets;

CREATE TABLE silver.stg_sales_targets AS
WITH cleaned AS (
    SELECT
        LOWER(silver.clean_text(plan_version))     AS plan_version,
        silver.to_date(version_date)               AS version_date,
        silver.to_date(effective_from)             AS effective_from,
        silver.to_date(effective_to)               AS effective_to,
        silver.clean_text(employee_id)             AS employee_id,
        silver.clean_text(employee_name)           AS employee_name,
        silver.clean_text(region)                  AS region,
        silver.clean_text(team)                    AS team,
        silver.to_num(year)::integer               AS year,
        silver.to_num(month)::integer              AS month,
        silver.to_num(target_revenue)              AS target_revenue,
        silver.to_num(target_quantity)::integer    AS target_quantity,
        silver.to_num(target_new_customers)::integer AS target_new_customers,
        sheet_name,
        source_file,
        batch_id,
        ingested_at
    FROM raw.sales_target_versions
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY plan_version, employee_id, year, month
                              ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE plan_version IS NOT NULL
      AND employee_id  IS NOT NULL
      AND year         IS NOT NULL
      AND month        IS NOT NULL
)
SELECT
    plan_version,
    employee_id,
    year,
    month,
    version_date,
    effective_from,
    effective_to,
    employee_name,
    region,
    team,
    target_revenue,
    target_quantity,
    target_new_customers,
    sheet_name,
    source_file,
    batch_id,
    ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_sales_targets
    ADD PRIMARY KEY (plan_version, employee_id, year, month);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: plan_version' AS test, COUNT(*) AS failures
    FROM silver.stg_sales_targets WHERE plan_version IS NULL
    UNION ALL
    SELECT 'not_null: employee_id', COUNT(*)
    FROM silver.stg_sales_targets WHERE employee_id IS NULL
    UNION ALL
    SELECT 'not_null: year', COUNT(*)
    FROM silver.stg_sales_targets WHERE year IS NULL
    UNION ALL
    SELECT 'not_null: month', COUNT(*)
    FROM silver.stg_sales_targets WHERE month IS NULL
    UNION ALL
    SELECT 'unique: (plan_version, employee_id, year, month)', COUNT(*)
    FROM (SELECT plan_version, employee_id, year, month
          FROM silver.stg_sales_targets
          GROUP BY plan_version, employee_id, year, month
          HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'month trong khoang 1-12', COUNT(*)
    FROM silver.stg_sales_targets WHERE month NOT BETWEEN 1 AND 12
    UNION ALL
    SELECT 'target_revenue >= 0', COUNT(*)
    FROM silver.stg_sales_targets WHERE target_revenue IS NULL OR target_revenue < 0
    UNION ALL
    SELECT 'effective_from <= effective_to', COUNT(*)
    FROM silver.stg_sales_targets WHERE effective_from > effective_to
    UNION ALL
    SELECT 'thang nam trong thoi gian hieu luc', COUNT(*)
    FROM silver.stg_sales_targets
    WHERE make_date(year, month, 1) NOT BETWEEN date_trunc('month', effective_from)::date
                                            AND effective_to
    UNION ALL
    SELECT 'so dong bi loai so voi nguon',
           (SELECT COUNT(*) FROM raw.sales_target_versions)
         - (SELECT COUNT(*) FROM silver.stg_sales_targets)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
