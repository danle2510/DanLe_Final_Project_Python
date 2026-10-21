-- =====================================================================
-- Task 2.3 - Model: silver.stg_sales_targets_versioned
-- Nguon: silver.stg_sales_targets (da lam sach, giu ca v1 va v2)
--
-- Logic version:
--   - Moi dong = target cua 1 nhan vien, 1 thang, trong 1 phien ban.
--   - Voi moi (employee_id, year, month), phien ban co so cao nhat la
--     phien ban dang hieu luc -> is_latest = TRUE.
--       T1-T6 : chi co v1          -> v1 la latest
--       T7-T12: co v1 va v2        -> v2 la latest, v1 bi thay the
--   - valid_from = ngay phien ban duoc ban hanh (version_date)
--     valid_to   = ngay truoc khi phien ban ke tiep ban hanh
--                  (NULL neu chua bi thay the)
--   - Neu sau nay co v3, logic tu dong chon v3 ma khong can sua code.
-- =====================================================================

-- ===== 1. MODEL =====
DROP VIEW  IF EXISTS silver.v_sales_targets_current;
DROP TABLE IF EXISTS silver.stg_sales_targets_versioned;

CREATE TABLE silver.stg_sales_targets_versioned AS
WITH base AS (
    SELECT
        *,
        -- 'v1' -> 1, 'v2' -> 2 (so sanh bang so, khong so sanh chu)
        REGEXP_REPLACE(plan_version, '[^0-9]', '', 'g')::integer AS version_number,
        make_date(year, month, 1)                               AS target_month
    FROM silver.stg_sales_targets
),
ranked AS (
    SELECT
        *,
        -- Phien ban moi nhat cua tung nhan vien / thang dung so 1
        ROW_NUMBER() OVER (
            PARTITION BY employee_id, year, month
            ORDER BY version_number DESC, version_date DESC
        ) AS version_rank,
        -- Ngay ban hanh cua phien ban ke tiep (neu co)
        LEAD(version_date) OVER (
            PARTITION BY employee_id, year, month
            ORDER BY version_number
        ) AS next_version_date
    FROM base
)
SELECT
    employee_id,
    year,
    month,
    target_month,
    plan_version,
    version_number,
    version_date,
    effective_from,
    effective_to,
    version_date            AS valid_from,
    next_version_date - 1   AS valid_to,
    (version_rank = 1)      AS is_latest,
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
FROM ranked;

ALTER TABLE silver.stg_sales_targets_versioned
    ADD PRIMARY KEY (employee_id, year, month, version_number);

-- View tien dung: chi lay target dang hieu luc (dung cho Gold layer)
CREATE VIEW silver.v_sales_targets_current AS
SELECT *
FROM silver.stg_sales_targets_versioned
WHERE is_latest;


-- ===== 2. TESTS (Subtask 2.3.3) =====
WITH t AS (SELECT * FROM silver.stg_sales_targets_versioned),
tests AS (
    -- Moi nhan vien / thang co DUNG 1 dong is_latest
    SELECT 'moi nhan vien/thang co dung 1 ban latest' AS test, COUNT(*) AS failures
    FROM (SELECT employee_id, year, month
          FROM t GROUP BY employee_id, year, month
          HAVING SUM(is_latest::int) <> 1) x
    UNION ALL
    -- T1-T6: ban latest phai la v1
    SELECT 'T1-T6: latest = v1', COUNT(*)
    FROM t WHERE is_latest AND month BETWEEN 1 AND 6 AND version_number <> 1
    UNION ALL
    -- T7-T12: neu co v2 thi latest phai la v2
    SELECT 'T7-T12: latest = v2 (khi co v2)', COUNT(*)
    FROM t
    WHERE is_latest AND month BETWEEN 7 AND 12 AND version_number <> 2
      AND EXISTS (SELECT 1 FROM t t2
                  WHERE t2.employee_id = t.employee_id AND t2.year = t.year
                    AND t2.month = t.month AND t2.version_number = 2)
    UNION ALL
    -- valid_to chi NULL khi la ban latest
    SELECT 'valid_to NULL <=> is_latest', COUNT(*)
    FROM t WHERE (valid_to IS NULL) <> is_latest
    UNION ALL
    SELECT 'valid_from <= valid_to', COUNT(*)
    FROM t WHERE valid_to < valid_from
    UNION ALL
    SELECT 'unique: (employee_id, year, month, version_number)', COUNT(*)
    FROM (SELECT employee_id, year, month, version_number
          FROM t GROUP BY 1, 2, 3, 4 HAVING COUNT(*) > 1) x
    UNION ALL
    -- Khong mat dong so voi stg_sales_targets
    SELECT 'so dong = stg_sales_targets',
           ABS((SELECT COUNT(*) FROM silver.stg_sales_targets) - (SELECT COUNT(*) FROM t))
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. KIEM TRA BANG MAT =====
-- Phien ban dang hieu luc theo tung thang
SELECT month, plan_version, COUNT(*) AS so_nhan_vien
FROM silver.v_sales_targets_current
GROUP BY month, plan_version
ORDER BY month, plan_version;

-- Nhan vien co target v1 o T7-T12 nhung KHONG co trong v2
SELECT DISTINCT v.employee_id, v.employee_name, e.status, e.resign_date
FROM silver.stg_sales_targets_versioned v
LEFT JOIN silver.stg_employees e ON e.employee_id = v.employee_id
WHERE v.is_latest AND v.month BETWEEN 7 AND 12 AND v.version_number = 1
ORDER BY v.employee_id;
