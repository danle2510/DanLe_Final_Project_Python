-- =====================================================================
-- Model: silver.stg_distributor_orders
-- Nguon: bronze.distributor_orders
-- Khoa chinh: (order_id, product_id)   -- moi dong la 1 san pham trong don
--
-- LUU Y: danh sach cot cua bang nay bi cat sau "expected_delivery_date, actual_".
-- Cot "actual_delivery_date" la du doan. Neu bang con cot khac phia sau,
-- them vao phan cleaned va SELECT cuoi theo cung khuon.
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS silver.stg_distributor_orders;

CREATE TABLE silver.stg_distributor_orders AS
WITH cleaned AS (
    SELECT
        silver.clean_text(order_id)                AS order_id,
        silver.to_date(order_date)                 AS order_date,
        silver.clean_text(distributor_id)          AS distributor_id,
        silver.clean_text(region)                  AS region,
        silver.clean_text(channel)                 AS channel,
        silver.clean_text(product_id)              AS product_id,
        silver.clean_text(product_category)        AS product_category,
        silver.to_num(qty_ordered)::integer        AS qty_ordered,
        silver.to_num(qty_delivered)::integer      AS qty_delivered,
        silver.to_num(fill_rate_pct)               AS fill_rate_pct,
        silver.to_num(unit_price_list)             AS unit_price_list,
        silver.to_num(distributor_price)           AS distributor_price,
        silver.to_num(gross_amount)                AS gross_amount,
        silver.to_num(delivered_amount)            AS delivered_amount,
        silver.to_date(expected_delivery_date)     AS expected_delivery_date,
        silver.to_date(actual_delivery_date)       AS actual_delivery_date,
        source_file,
        batch_id,
        ingested_at
    FROM bronze.distributor_orders
),
deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY order_id, product_id
                              ORDER BY ingested_at DESC) AS rn
    FROM cleaned
    WHERE order_id   IS NOT NULL
      AND product_id IS NOT NULL
      AND order_date IS NOT NULL
)
SELECT
    order_id,
    product_id,
    order_date,
    EXTRACT(YEAR    FROM order_date)::int AS order_year,
    EXTRACT(QUARTER FROM order_date)::int AS order_quarter,
    EXTRACT(MONTH   FROM order_date)::int AS order_month,
    distributor_id, region, channel, product_category,
    qty_ordered, qty_delivered, fill_rate_pct,
    unit_price_list, distributor_price, gross_amount, delivered_amount,
    expected_delivery_date, actual_delivery_date,
    source_file, batch_id, ingested_at
FROM deduped
WHERE rn = 1;

ALTER TABLE silver.stg_distributor_orders ADD PRIMARY KEY (order_id, product_id);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'not_null: order_id' AS test, COUNT(*) AS failures
    FROM silver.stg_distributor_orders WHERE order_id IS NULL
    UNION ALL
    SELECT 'not_null: product_id', COUNT(*)
    FROM silver.stg_distributor_orders WHERE product_id IS NULL
    UNION ALL
    SELECT 'not_null: order_date', COUNT(*)
    FROM silver.stg_distributor_orders WHERE order_date IS NULL
    UNION ALL
    SELECT 'not_null: distributor_id', COUNT(*)
    FROM silver.stg_distributor_orders WHERE distributor_id IS NULL
    UNION ALL
    SELECT 'unique: (order_id, product_id)', COUNT(*)
    FROM (SELECT order_id, product_id FROM silver.stg_distributor_orders
          GROUP BY order_id, product_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'qty_ordered > 0', COUNT(*)
    FROM silver.stg_distributor_orders WHERE qty_ordered IS NULL OR qty_ordered <= 0
    UNION ALL
    SELECT 'qty_delivered >= 0', COUNT(*)
    FROM silver.stg_distributor_orders WHERE qty_delivered < 0
    UNION ALL
    SELECT 'gross_amount >= 0', COUNT(*)
    FROM silver.stg_distributor_orders WHERE gross_amount < 0
    UNION ALL
    SELECT 'expected_delivery_date >= order_date', COUNT(*)
    FROM silver.stg_distributor_orders WHERE expected_delivery_date < order_date
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.distributor_orders)
         - (SELECT COUNT(*) FROM silver.stg_distributor_orders)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;
