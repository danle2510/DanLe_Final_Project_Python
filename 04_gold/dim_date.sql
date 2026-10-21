-- =====================================================================
-- Task 3.1.1 - gold.dim_date
-- Calendar table tu 2022-01-01 den 2026-12-31 (1 dong / 1 ngay)
--
-- Nam tai chinh (FY) bat dau thang 9, ket thuc thang 8 nam sau:
--   FY2023 = 01/09/2023 -> 31/08/2024
--   => thang 9-12 : fiscal_year = year
--      thang 1-8  : fiscal_year = year - 1
-- =====================================================================

-- ===== 1. MODEL =====
CREATE SCHEMA IF NOT EXISTS gold;

DROP TABLE IF EXISTS gold.dim_date CASCADE;

CREATE TABLE gold.dim_date AS
WITH days AS (
    SELECT gs::date AS d
    FROM generate_series('2022-01-01'::date, '2026-12-31'::date, INTERVAL '1 day') AS gs
),
base AS (
    SELECT
        d,
        EXTRACT(YEAR  FROM d)::int AS y,
        EXTRACT(MONTH FROM d)::int AS m
    FROM days
)
SELECT
    TO_CHAR(d, 'YYYYMMDD')::int                  AS date_key,       -- 20240115
    d                                            AS full_date,
    -- Ngay / tuan
    EXTRACT(DAY FROM d)::int                     AS day_of_month,
    EXTRACT(ISODOW FROM d)::int                  AS day_of_week,    -- 1 = Thu 2 ... 7 = Chu nhat
    TO_CHAR(d, 'FMDay')                          AS day_name,
    EXTRACT(ISODOW FROM d) IN (6, 7)             AS is_weekend,
    EXTRACT(WEEK FROM d)::int                    AS week_of_year,   -- tuan ISO
    -- Thang / quy / nam (lich)
    m                                            AS month,
    TO_CHAR(d, 'FMMonth')                        AS month_name,
    TO_CHAR(d, 'YYYY-MM')                        AS year_month,
    EXTRACT(QUARTER FROM d)::int                 AS quarter,
    y                                            AS year,
    (EXTRACT(DAY FROM d) = 1)                    AS is_month_start,
    (d = (date_trunc('month', d) + INTERVAL '1 month - 1 day')::date) AS is_month_end,
    -- Nam tai chinh (bat dau thang 9)
    CASE WHEN m >= 9 THEN y ELSE y - 1 END       AS fiscal_year,
    ((m + 3) % 12) + 1                           AS fiscal_month,   -- T9 = 1 ... T8 = 12
    (((m + 3) % 12) / 3) + 1                     AS fiscal_quarter  -- T9-T11 = Q1 ... T6-T8 = Q4
FROM base;

ALTER TABLE gold.dim_date ADD PRIMARY KEY (date_key);
CREATE UNIQUE INDEX ux_dim_date_full_date ON gold.dim_date (full_date);


-- ===== 2. TESTS (CHECKPOINT) =====
WITH tests AS (
    SELECT 'du ngay tu 2022-01-01' AS test,
           CASE WHEN MIN(full_date) = '2022-01-01' THEN 0 ELSE 1 END AS failures
    FROM gold.dim_date
    UNION ALL
    SELECT 'du ngay den 2026-12-31',
           CASE WHEN MAX(full_date) = '2026-12-31' THEN 0 ELSE 1 END
    FROM gold.dim_date
    UNION ALL
    SELECT 'khong thieu ngay nao (1826 dong)',
           ABS(COUNT(*) - 1826)
    FROM gold.dim_date
    UNION ALL
    SELECT 'unique: full_date', COUNT(*) - COUNT(DISTINCT full_date)
    FROM gold.dim_date
    UNION ALL
    SELECT 'fiscal_year = 2023 cho 2023-10-01', COUNT(*)
    FROM gold.dim_date WHERE full_date = '2023-10-01' AND fiscal_year <> 2023
    UNION ALL
    SELECT 'fiscal_year = 2023 cho 2024-01-01', COUNT(*)
    FROM gold.dim_date WHERE full_date = '2024-01-01' AND fiscal_year <> 2023
    UNION ALL
    SELECT 'fiscal_year = 2023 cho 2024-08-31 (ngay cuoi FY)', COUNT(*)
    FROM gold.dim_date WHERE full_date = '2024-08-31' AND fiscal_year <> 2023
    UNION ALL
    SELECT 'fiscal_year = 2024 cho 2024-09-01 (ngay dau FY moi)', COUNT(*)
    FROM gold.dim_date WHERE full_date = '2024-09-01' AND fiscal_year <> 2024
    UNION ALL
    SELECT 'thang 9 la fiscal_month 1, quy 1', COUNT(*)
    FROM gold.dim_date WHERE month = 9 AND (fiscal_month <> 1 OR fiscal_quarter <> 1)
    UNION ALL
    SELECT 'thang 8 la fiscal_month 12, quy 4', COUNT(*)
    FROM gold.dim_date WHERE month = 8 AND (fiscal_month <> 12 OR fiscal_quarter <> 4)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. XEM MAU =====
SELECT full_date, month, quarter, year, fiscal_year, fiscal_month, fiscal_quarter
FROM gold.dim_date
WHERE full_date IN ('2023-08-31', '2023-09-01', '2023-10-01',
                    '2024-01-01', '2024-08-31', '2024-09-01')
ORDER BY full_date;
