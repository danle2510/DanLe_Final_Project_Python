-- =====================================================================
-- gold.fact_targets  (Temporal)
-- Grain: 1 dong = 1 nhan vien x 1 thang x 1 phien ban target
-- Nguon: silver.stg_sales_targets_versioned
--
-- Temporal: moi dong co valid_from / valid_to = khoang thoi gian phien
-- ban do la "target dang duoc dung". Cho phep hoi:
--   "Tai ngay X, target thang Y cua NV Z la bao nhieu?"
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS gold.fact_targets CASCADE;

CREATE TABLE gold.fact_targets AS
SELECT
    -- Khoa
    t.employee_id,
    t.year,
    t.month,
    t.version_number,
    d.date_key                       AS month_date_key,
    e.employee_sk,
    -- Phien ban
    t.plan_version,
    t.version_date,
    t.effective_from,
    t.effective_to,
    t.valid_from,
    t.valid_to,
    t.is_latest,
    -- So do
    t.target_revenue,
    t.target_quantity,
    t.target_new_customers
FROM silver.stg_sales_targets_versioned t
JOIN gold.dim_date d
       ON d.full_date = t.target_month
LEFT JOIN gold.dim_employees e
       ON e.employee_code = t.employee_id
      AND (t.target_month + INTERVAL '1 month - 1 day')::date
          BETWEEN e.effective_from AND e.effective_to;

ALTER TABLE gold.fact_targets
    ADD PRIMARY KEY (employee_id, year, month, version_number);
ALTER TABLE gold.fact_targets
    ADD CONSTRAINT fk_fact_targets_date
    FOREIGN KEY (month_date_key) REFERENCES gold.dim_date (date_key);
ALTER TABLE gold.fact_targets
    ADD CONSTRAINT fk_fact_targets_employee
    FOREIGN KEY (employee_sk) REFERENCES gold.dim_employees (employee_sk);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'so dong = stg_sales_targets_versioned' AS test,
           ABS((SELECT COUNT(*) FROM silver.stg_sales_targets_versioned)
             - (SELECT COUNT(*) FROM gold.fact_targets)) AS failures
    UNION ALL
    SELECT 'not_null: employee_sk', COUNT(*)
    FROM gold.fact_targets WHERE employee_sk IS NULL
    UNION ALL
    SELECT 'moi NV/thang co dung 1 ban is_latest', COUNT(*)
    FROM (SELECT employee_id, year, month FROM gold.fact_targets
          GROUP BY 1, 2, 3 HAVING SUM(is_latest::int) <> 1) x
    UNION ALL
    SELECT 'tong target is_latest = v_sales_targets_current',
           CASE WHEN (SELECT SUM(target_revenue) FROM gold.fact_targets WHERE is_latest)
                   = (SELECT SUM(target_revenue) FROM silver.v_sales_targets_current)
                THEN 0 ELSE 1 END
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. TRUY VAN TEMPORAL (as-of) =====
-- Target thang 8/2024 theo goc nhin tai 2 thoi diem khac nhau:
--   ngay 2024-06-15 (chua co v2) -> thay v1
--   ngay 2024-08-01 (da co v2)   -> thay v2
SELECT DATE '2024-06-15' AS nhin_tai_ngay, plan_version,
       SUM(target_revenue) AS tong_target_thang_8
FROM gold.fact_targets
WHERE year = 2024 AND month = 8
  AND valid_from <= DATE '2024-06-15'
  AND (valid_to IS NULL OR valid_to >= DATE '2024-06-15')
GROUP BY plan_version
UNION ALL
SELECT DATE '2024-08-01', plan_version, SUM(target_revenue)
FROM gold.fact_targets
WHERE year = 2024 AND month = 8
  AND valid_from <= DATE '2024-08-01'
  AND (valid_to IS NULL OR valid_to >= DATE '2024-08-01')
GROUP BY plan_version;
