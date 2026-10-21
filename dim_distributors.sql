-- =====================================================================
-- gold.dim_distributors  (SCD Type 2)
-- Nguon: silver.stg_distributors
--
-- distributor_master hien chi co 1 dong / nha phan phoi (138 dong, khong
-- trung) nen moi nha phan phoi co 1 ban ghi, is_current = TRUE.
-- Bang van theo cau truc SCD Type 2 (surrogate key, effective_from/to,
-- is_current) de khi tier/kenh thay doi se them ban ghi moi.
-- Phan 4 cuoi file kiem tra xem don hang co cho thay lich su thay doi khong.
--
-- effective_from = ngay som nhat giua join_date va don hang dau tien
-- (de moi don hang deu join duoc).
-- =====================================================================

-- ===== 1. MODEL =====
DROP TABLE IF EXISTS gold.dim_distributors CASCADE;

CREATE TABLE gold.dim_distributors AS
WITH first_order AS (
    SELECT distributor_id, MIN(order_date) AS first_order_date
    FROM silver.stg_distributor_orders
    GROUP BY distributor_id
)
SELECT
    ROW_NUMBER() OVER (ORDER BY d.distributor_id)::int  AS distributor_sk,
    d.distributor_id                                    AS distributor_code,
    d.distributor_name,
    d.tier,
    d.channel,
    d.province,
    d.region,
    d.contact_person,
    d.phone,
    d.email,
    d.tax_code,
    d.join_date,
    d.credit_limit,
    d.status,
    d.assigned_supervisor_id,
    1                                                   AS scd_version,
    COALESCE(LEAST(d.join_date, fo.first_order_date), DATE '2000-01-01') AS effective_from,
    DATE '9999-12-31'                                   AS effective_to,
    TRUE                                                AS is_current
FROM silver.stg_distributors d
LEFT JOIN first_order fo ON fo.distributor_id = d.distributor_id;

ALTER TABLE gold.dim_distributors ADD PRIMARY KEY (distributor_sk);
CREATE UNIQUE INDEX ux_dim_distributors_code_from
    ON gold.dim_distributors (distributor_code, effective_from);


-- ===== 2. TESTS =====
WITH tests AS (
    SELECT 'so nha phan phoi = stg_distributors' AS test,
           ABS((SELECT COUNT(*) FROM silver.stg_distributors)
             - (SELECT COUNT(DISTINCT distributor_code) FROM gold.dim_distributors)) AS failures
    UNION ALL
    SELECT 'moi nha phan phoi co dung 1 ban is_current', COUNT(*)
    FROM (SELECT distributor_code FROM gold.dim_distributors
          GROUP BY distributor_code HAVING SUM(is_current::int) <> 1) x
    UNION ALL
    SELECT 'effective_from <= effective_to', COUNT(*)
    FROM gold.dim_distributors WHERE effective_from > effective_to
    UNION ALL
    SELECT 'moi don hang NPP join duoc dung 1 ban ghi', COUNT(*)
    FROM (SELECT o.order_id, o.product_id, COUNT(d.distributor_sk) AS n
          FROM silver.stg_distributor_orders o
          LEFT JOIN gold.dim_distributors d
                 ON d.distributor_code = o.distributor_id
                AND o.order_date BETWEEN d.effective_from AND d.effective_to
          GROUP BY o.order_id, o.product_id) x
    WHERE n <> 1
)
SELECT test, failures,
       CASE WHEN failures = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM tests;


-- ===== 3. XEM MAU =====
SELECT tier, channel, COUNT(*) AS so_npp
FROM gold.dim_distributors
GROUP BY tier, channel
ORDER BY tier, channel;


-- ===== 4. KIEM TRA LICH SU: NPP doi vung/kenh trong don hang? =====
-- Neu query nay tra ve dong nao, gui ket qua de bo sung lich su SCD2.
SELECT distributor_id,
       COUNT(DISTINCT region)  AS so_vung,
       COUNT(DISTINCT channel) AS so_kenh
FROM silver.stg_distributor_orders
GROUP BY distributor_id
HAVING COUNT(DISTINCT region) > 1 OR COUNT(DISTINCT channel) > 1;
