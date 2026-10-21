-- =====================================================================
-- Task 3.1.2 - gold.dim_employees (SCD Type 2)
--
-- Nguon lich su: employee_master va territory_mapping KHONG co lich su
-- doi vung (moi NV 1 dong). Lich su lay tu cac phien ban target:
--   - v1 (hieu luc 2024-01-01): vung/team dau nam
--   - v2 (hieu luc 2024-07-01): vung/team sau dieu chinh
--   => 5 NV doi vung tu thang 7 -> moi nguoi 2 ban ghi.
-- NV khong co target -> lay vung/team tu employee_master (1 ban ghi).
--
-- Quy uoc:
--   - effective_from ban ghi dau = ngay vao lam (neu som hon)
--   - effective_to ban ghi cu   = ngay doi vung - 1
--   - effective_to ban ghi moi nhat = 9999-12-31, is_current = TRUE
--   - Join voi fact: ON d.employee_code = f.employee_id
--                    AND f.order_date BETWEEN d.effective_from AND d.effective_to
-- =====================================================================

-- ===== 1. MODEL =====
CREATE SCHEMA IF NOT EXISTS gold;

DROP TABLE IF EXISTS gold.dim_employees CASCADE;

CREATE TABLE gold.dim_employees AS
WITH target_assignments AS (
    -- Vung/team cua moi NV trong tung phien ban target
    SELECT DISTINCT ON (employee_id, version_number)
        employee_id,
        version_number,
        effective_from AS change_date,
        region,
        team
    FROM silver.stg_sales_targets_versioned
    ORDER BY employee_id, version_number, month
),
master_only AS (
    -- NV khong co target: dung thong tin trong employee_master
    SELECT
        e.employee_id,
        0 AS version_number,
        COALESCE(e.join_date, DATE '2000-01-01') AS change_date,
        e.region,
        e.team
    FROM silver.stg_employees e
    WHERE NOT EXISTS (SELECT 1 FROM target_assignments t WHERE t.employee_id = e.employee_id)
),
all_assignments AS (
    SELECT * FROM target_assignments
    UNION ALL
    SELECT * FROM master_only
),
changes AS (
    -- So sanh voi phien ban truoc de tim lan doi vung/team
    SELECT *,
           ROW_NUMBER() OVER w AS rn,
           LAG(region)  OVER w AS prev_region,
           LAG(team)    OVER w AS prev_team
    FROM all_assignments
    WINDOW w AS (PARTITION BY employee_id ORDER BY change_date, version_number)
),
periods AS (
    -- Chi giu ban ghi dau tien + cac lan thuc su thay doi
    SELECT
        employee_id,
        region,
        team,
        change_date,
        ROW_NUMBER() OVER (PARTITION BY employee_id ORDER BY change_date) AS scd_version,
        LEAD(change_date) OVER (PARTITION BY employee_id ORDER BY change_date) AS next_change
    FROM changes
    WHERE rn = 1
       OR region IS DISTINCT FROM prev_region
       OR team   IS DISTINCT FROM prev_team
)
SELECT
    ROW_NUMBER() OVER (ORDER BY p.employee_id, p.scd_version)::int AS employee_sk,   -- surrogate key
    p.employee_id                                                  AS employee_code, -- business key
    e.full_name,
    e.gender,
    e.date_of_birth,
    e.join_date,
    e.position,
    e.email,
    e.phone,
    e.status,
    e.resign_date,
    p.region,
    p.team,
    p.scd_version,
    CASE WHEN p.scd_version = 1 AND e.join_date < p.change_date
         THEN e.join_date ELSE p.change_date END                  AS effective_from,
    COALESCE(p.next_change - 1, DATE '9999-12-31')                AS effective_to,
    (p.next_change IS NULL)                                       AS is_current
FROM periods p
LEFT JOIN silver.stg_employees e ON e.employee_id = p.employee_id;

ALTER TABLE gold.dim_employees ADD PRIMARY KEY (employee_sk);
CREATE UNIQUE INDEX ux_dim_employees_code_from ON gold.dim_employees (employee_code, effective_from);


-- ===== 2. TESTS (CHECKPOINT) =====
WITH d AS (
    SELECT *,
           LAG(effective_to) OVER (PARTITION BY employee_code ORDER BY effective_from) AS prev_to
    FROM gold.dim_employees
),
moved AS (
    -- NV doi vung/team giua v1 va v2
    SELECT employee_id
    FROM silver.stg_sales_targets
    GROUP BY employee_id
    HAVING COUNT(DISTINCT plan_version) > 1
       AND COUNT(DISTINCT (region, team)) > 1
),
tests AS (
    SELECT 'NV doi vung co 2+ ban ghi' AS test, COUNT(*) AS failures
    FROM moved m
    WHERE (SELECT COUNT(*) FROM gold.dim_employees d2 WHERE d2.employee_code = m.employee_id) < 2
    UNION ALL
    SELECT 'moi NV co dung 1 ban is_current', COUNT(*)
    FROM (SELECT employee_code FROM gold.dim_employees
          GROUP BY employee_code HAVING SUM(is_current::int) <> 1) x
    UNION ALL
    SELECT 'is_current chi cho ban ghi moi nhat', COUNT(*)
    FROM gold.dim_employees d1
    WHERE is_current
      AND effective_from < (SELECT MAX(effective_from) FROM gold.dim_employees d2
                            WHERE d2.employee_code = d1.employee_code)
    UNION ALL
    SELECT 'ban is_current co effective_to = 9999-12-31', COUNT(*)
    FROM gold.dim_employees WHERE is_current AND effective_to <> DATE '9999-12-31'
    UNION ALL
    SELECT 'effective_from <= effective_to', COUNT(*)
    FROM gold.dim_employees WHERE effective_from > effective_to
    UNION ALL
    SELECT 'khong chong lan / khong ho giua cac ban ghi', COUNT(*)
    FROM d WHERE prev_to IS NOT NULL AND effective_from <> prev_to + 1
    UNION ALL
    SELECT 'moi NV trong stg_employees deu co trong dim', COUNT(*)
    FROM silver.stg_employees e
    WHERE NOT EXISTS (SELECT 1 FROM gold.dim_employees d3 WHERE d3.employee_code = e.employee_id)
    UNION ALL
    SELECT 'moi giao dich ban join duoc dung 1 ban ghi NV', COUNT(*)
    FROM (SELECT f.order_id, f.product_id, COUNT(d4.employee_sk) AS n
          FROM silver.stg_sales_transactions f
          LEFT JOIN gold.dim_employees d4
                 ON d4.employee_code = f.employee_id
                AND f.order_date BETWEEN d4.effective_from AND d4.effective_to
          GROUP BY f.order_id, f.product_id) x
    WHERE n <> 1
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. XEM MAU: 5 NV doi vung =====
SELECT employee_sk, employee_code, full_name, region, team,
       scd_version, effective_from, effective_to, is_current
FROM gold.dim_employees
WHERE employee_code IN (SELECT employee_code FROM gold.dim_employees
                        GROUP BY employee_code HAVING COUNT(*) > 1)
ORDER BY employee_code, effective_from;

-- Tong quan
SELECT COUNT(*)                              AS so_ban_ghi,
       COUNT(DISTINCT employee_code)         AS so_nhan_vien,
       COUNT(*) FILTER (WHERE is_current)    AS so_ban_current
FROM gold.dim_employees;
