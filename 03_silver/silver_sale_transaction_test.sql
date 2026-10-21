WITH tests AS (
    SELECT 'not_null: order_id' AS test, COUNT(*) AS failures
    FROM silver.stg_sales_transactions WHERE order_id IS NULL
    UNION ALL
    SELECT 'not_null: product_id', COUNT(*)
    FROM silver.stg_sales_transactions WHERE product_id IS NULL
    UNION ALL
    SELECT 'not_null: order_date', COUNT(*)
    FROM silver.stg_sales_transactions WHERE order_date IS NULL
    UNION ALL
    SELECT 'not_null: customer_id', COUNT(*)
    FROM silver.stg_sales_transactions WHERE customer_id IS NULL
    UNION ALL
    SELECT 'unique: (order_id, product_id)', COUNT(*)
    FROM (SELECT order_id, product_id FROM silver.stg_sales_transactions
          GROUP BY order_id, product_id HAVING COUNT(*) > 1) t
    UNION ALL
    SELECT 'quantity > 0', COUNT(*)
    FROM silver.stg_sales_transactions WHERE quantity IS NULL OR quantity <= 0
    UNION ALL
    SELECT 'net_amount >= 0', COUNT(*)
    FROM silver.stg_sales_transactions WHERE net_amount IS NULL OR net_amount < 0
    UNION ALL
    SELECT 'net_amount = gross_amount - discount_amount', COUNT(*)
    FROM silver.stg_sales_transactions
    WHERE ABS(net_amount - (gross_amount - discount_amount)) > 1
    UNION ALL
    SELECT 'so dong bi loai so voi bronze',
           (SELECT COUNT(*) FROM bronze.sales_transactions)
         - (SELECT COUNT(*) FROM silver.stg_sales_transactions)
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;