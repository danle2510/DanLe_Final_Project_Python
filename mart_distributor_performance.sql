-- =====================================================================
-- gold.mart_distributor_performance  (Mart / Platinum, phuc vu Power BI)
-- Grain: 1 dong = 1 nha phan phoi x 1 thang
-- Nguon: silver.stg_distributor_orders + gold.dim_distributors + gold.dim_date
--
-- Chi so:
--   fill_rate_pct      = so luong giao / so luong dat
--   on_time_rate_pct   = dong giao dung hoac truoc ngay hen / dong da giao
--   avg_lead_time_days = so ngay tu dat den giao thuc te
--   revenue_rank_in_month = thu hang theo gia tri giao trong thang
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS gold.mart_distributor_performance CASCADE;

CREATE TABLE gold.mart_distributor_performance AS
WITH agg AS (
    SELECT
        distributor_id,
        date_trunc('month', order_date)::date                         AS month_start,
        COUNT(DISTINCT order_id)                                      AS total_orders,
        COUNT(*)                                                      AS order_lines,
        COUNT(DISTINCT product_id)                                    AS distinct_products,
        SUM(qty_ordered)                                              AS qty_ordered,
        SUM(qty_delivered)                                            AS qty_delivered,
        SUM(gross_amount)                                             AS gross_amount,
        SUM(delivered_amount)                                         AS delivered_amount,
        COUNT(*) FILTER (WHERE actual_delivery_date IS NOT NULL)      AS delivered_lines,
        COUNT(*) FILTER (WHERE actual_delivery_date <= expected_delivery_date) AS on_time_lines,
        ROUND(AVG(actual_delivery_date - order_date), 1)              AS avg_lead_time_days
    FROM silver.stg_distributor_orders
    GROUP BY 1, 2
)
SELECT
    -- Khoa
    a.distributor_id,
    a.month_start,
    dd.date_key                                                       AS month_date_key,
    d.distributor_sk,
    -- Thoi gian
    dd.year,
    dd.month,
    dd.year_month,
    dd.quarter,
    dd.fiscal_year,
    dd.fiscal_quarter,
    -- Nha phan phoi (ban ghi hieu luc tai cuoi thang)
    d.distributor_name,
    d.tier,
    d.channel,
    d.region,
    d.province,
    d.assigned_supervisor_id,
    d.credit_limit,
    -- So do
    a.total_orders,
    a.order_lines,
    a.distinct_products,
    a.qty_ordered,
    a.qty_delivered,
    a.gross_amount,
    a.delivered_amount,
    a.delivered_lines,
    a.on_time_lines,
    a.avg_lead_time_days,
    -- Chi so hieu suat
    ROUND(100.0 * a.qty_delivered    / NULLIF(a.qty_ordered, 0), 2)     AS fill_rate_pct,
    ROUND(100.0 * a.delivered_amount / NULLIF(a.gross_amount, 0), 2)    AS delivered_value_pct,
    ROUND(100.0 * a.on_time_lines    / NULLIF(a.delivered_lines, 0), 2) AS on_time_rate_pct,
    RANK() OVER (PARTITION BY a.month_start ORDER BY a.delivered_amount DESC) AS revenue_rank_in_month
FROM agg a
JOIN gold.dim_date dd
       ON dd.full_date = a.month_start
LEFT JOIN gold.dim_distributors d
       ON d.distributor_code = a.distributor_id
      AND (a.month_start + INTERVAL '1 month - 1 day')::date
          BETWEEN d.effective_from AND d.effective_to;

ALTER TABLE gold.mart_distributor_performance
    ADD PRIMARY KEY (distributor_id, month_start);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'unique: (distributor_id, month_start)' AS test,
           COUNT(*) - COUNT(DISTINCT (distributor_id, month_start)) AS failures
    FROM gold.mart_distributor_performance
    UNION ALL
    SELECT 'not_null: distributor_sk (NPP co trong dim)', COUNT(*)
    FROM gold.mart_distributor_performance WHERE distributor_sk IS NULL
    UNION ALL
    SELECT 'tong gross_amount khop voi silver',
           CASE WHEN (SELECT SUM(gross_amount) FROM gold.mart_distributor_performance)
                   = (SELECT SUM(gross_amount) FROM silver.stg_distributor_orders)
                THEN 0 ELSE 1 END
    UNION ALL
    SELECT 'tong so don khop voi silver',
           ABS((SELECT SUM(total_orders) FROM gold.mart_distributor_performance)
             - (SELECT COUNT(DISTINCT (distributor_id, order_id, date_trunc('month', order_date)))
                FROM silver.stg_distributor_orders))
    UNION ALL
    SELECT 'fill_rate_pct trong khoang 0-100', COUNT(*)
    FROM gold.mart_distributor_performance WHERE fill_rate_pct < 0 OR fill_rate_pct > 100
    UNION ALL
    SELECT 'on_time_rate_pct trong khoang 0-100', COUNT(*)
    FROM gold.mart_distributor_performance WHERE on_time_rate_pct < 0 OR on_time_rate_pct > 100
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. XEM MAU =====
-- Top 10 NPP theo gia tri giao ca nam
SELECT distributor_id, distributor_name, tier,
       SUM(delivered_amount) AS gia_tri_giao,
       ROUND(100.0 * SUM(qty_delivered) / NULLIF(SUM(qty_ordered), 0), 2) AS fill_rate,
       ROUND(100.0 * SUM(on_time_lines) / NULLIF(SUM(delivered_lines), 0), 2) AS on_time_rate
FROM gold.mart_distributor_performance
GROUP BY distributor_id, distributor_name, tier
ORDER BY gia_tri_giao DESC
LIMIT 10;

-- Hieu suat theo tier
SELECT tier,
       COUNT(DISTINCT distributor_id) AS so_npp,
       ROUND(100.0 * SUM(qty_delivered) / NULLIF(SUM(qty_ordered), 0), 2) AS fill_rate,
       ROUND(100.0 * SUM(on_time_lines) / NULLIF(SUM(delivered_lines), 0), 2) AS on_time_rate
FROM gold.mart_distributor_performance
GROUP BY tier
ORDER BY tier;
