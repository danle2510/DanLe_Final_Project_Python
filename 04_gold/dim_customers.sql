-- =====================================================================
-- gold.dim_customers  (SCD Type 1: ghi de, khong giu lich su)
-- Nguon: silver.stg_customers + stg_territories + gold.fact_sales
--
-- Loyalty tier (gia dinh, ghi vao tai lieu): xep hang khach theo tong
-- doanh thu tron doi trong fact_sales:
--   top 10%  -> Platinum | 10-30% -> Gold | 30-60% -> Silver | con lai -> Bronze
--   chua mua -> No Purchase
-- Khach chua co territory (khoang 157 khach) -> territory_id = 'Unassigned'
-- Can chay sau: fact_sales.sql
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS gold.dim_customers CASCADE;

CREATE TABLE gold.dim_customers AS
WITH sales AS (
    SELECT customer_id,
           MIN(order_date)          AS first_order_date,
           MAX(order_date)          AS last_order_date,
           COUNT(DISTINCT order_id) AS total_orders,
           SUM(net_amount)          AS lifetime_revenue
    FROM gold.fact_sales
    GROUP BY customer_id
),
ranked AS (
    SELECT customer_id,
           PERCENT_RANK() OVER (ORDER BY lifetime_revenue DESC) AS revenue_rank_pct
    FROM sales
),
terr AS (
    SELECT DISTINCT ON (customer_id)
           customer_id, territory_id, employee_id, team
    FROM silver.stg_territories
    ORDER BY customer_id, effective_date DESC NULLS LAST
)
SELECT
    ROW_NUMBER() OVER (ORDER BY c.customer_id)::int   AS customer_sk,
    c.customer_id,
    c.customer_name,
    c.customer_type,
    c.channel,
    c.province,
    c.region,
    c.address,
    c.phone,
    c.tax_code,
    c.join_date,
    c.credit_limit,
    c.status,
    COALESCE(t.territory_id, 'Unassigned')            AS territory_id,
    t.employee_id                                     AS territory_employee_id,
    t.team                                            AS territory_team,
    (t.territory_id IS NOT NULL)                      AS has_territory,
    s.first_order_date,
    s.last_order_date,
    COALESCE(s.total_orders, 0)                       AS total_orders,
    COALESCE(s.lifetime_revenue, 0)                   AS lifetime_revenue,
    CASE
        WHEN s.customer_id IS NULL       THEN 'No Purchase'
        WHEN r.revenue_rank_pct < 0.10   THEN 'Platinum'
        WHEN r.revenue_rank_pct < 0.30   THEN 'Gold'
        WHEN r.revenue_rank_pct < 0.60   THEN 'Silver'
        ELSE                                  'Bronze'
    END                                               AS loyalty_tier,
    CURRENT_TIMESTAMP                                 AS updated_at
FROM silver.stg_customers c
LEFT JOIN sales  s ON s.customer_id = c.customer_id
LEFT JOIN ranked r ON r.customer_id = c.customer_id
LEFT JOIN terr   t ON t.customer_id = c.customer_id;

ALTER TABLE gold.dim_customers ADD PRIMARY KEY (customer_sk);
CREATE UNIQUE INDEX ux_dim_customers_id ON gold.dim_customers (customer_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'so dong = stg_customers' AS test,
           ABS((SELECT COUNT(*) FROM silver.stg_customers)
             - (SELECT COUNT(*) FROM gold.dim_customers)) AS failures
    UNION ALL
    SELECT 'unique: customer_id', COUNT(*) - COUNT(DISTINCT customer_id)
    FROM gold.dim_customers
    UNION ALL
    SELECT 'not_null: loyalty_tier', COUNT(*)
    FROM gold.dim_customers WHERE loyalty_tier IS NULL
    UNION ALL
    SELECT 'moi khach trong fact_sales co trong dim', COUNT(DISTINCT f.customer_id)
    FROM gold.fact_sales f
    WHERE NOT EXISTS (SELECT 1 FROM gold.dim_customers d WHERE d.customer_id = f.customer_id)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. XEM MAU =====
SELECT loyalty_tier, COUNT(*) AS so_khach, SUM(lifetime_revenue) AS doanh_thu
FROM gold.dim_customers
GROUP BY loyalty_tier
ORDER BY doanh_thu DESC;

SELECT has_territory, COUNT(*) AS so_khach
FROM gold.dim_customers
GROUP BY has_territory;
