-- Prevent fan-out: payments and line items have many rows per order.
-- Aggregate each at its own grain BEFORE joining them to orders.
CREATE OR REPLACE VIEW mart.order_fact AS
WITH item_totals AS (
 SELECT order_id, COUNT(*) AS item_count, SUM(price) AS merchandise_value,
        SUM(freight_value) AS freight_value
 FROM raw.order_items GROUP BY order_id
), payment_totals AS (
 SELECT order_id, SUM(payment_value) AS payment_value, COUNT(*) AS payment_count
 FROM raw.payments GROUP BY order_id
), review_ranked AS (
 SELECT order_id, review_score,
        ROW_NUMBER() OVER (PARTITION BY order_id
          ORDER BY review_answer_timestamp DESC NULLS LAST, review_creation_date DESC NULLS LAST,
                   review_id DESC NULLS LAST, review_score DESC NULLS LAST) AS rn
 FROM raw.reviews
)
SELECT o.order_id, c.customer_unique_id, c.customer_state,
 CAST(o.order_purchase_timestamp AS DATE) AS order_date,
 CAST(DATE_TRUNC('month',o.order_purchase_timestamp) AS DATE) AS order_month,
 o.order_status,
 CASE WHEN o.order_status='delivered' THEN 1 ELSE 0 END AS delivered_flag,
 CASE WHEN o.order_status IN ('canceled','unavailable') THEN 1 ELSE 0 END AS failed_flag,
 COALESCE(i.item_count,0) AS item_count,
 COALESCE(i.merchandise_value,0) AS merchandise_value,
 COALESCE(i.freight_value,0) AS freight_value,
 p.payment_value,p.payment_count,r.review_score,
 CASE WHEN o.order_status='delivered' AND o.order_delivered_customer_date IS NOT NULL
           AND o.order_estimated_delivery_date IS NOT NULL
      THEN CASE WHEN CAST(o.order_delivered_customer_date AS DATE)>CAST(o.order_estimated_delivery_date AS DATE)
              THEN 1 ELSE 0 END END AS late_flag,
 CASE WHEN o.order_status='delivered' AND o.order_delivered_customer_date>=o.order_purchase_timestamp
      THEN CAST(o.order_delivered_customer_date AS DATE)-CAST(o.order_purchase_timestamp AS DATE) END AS delivery_days
FROM raw.orders o
JOIN raw.customers c ON c.customer_id=o.customer_id
LEFT JOIN item_totals i ON i.order_id=o.order_id
LEFT JOIN payment_totals p ON p.order_id=o.order_id
LEFT JOIN review_ranked r ON r.order_id=o.order_id AND r.rn=1;

-- Each row represents one line item; useful for category and seller analytics.
-- Do not attach whole-order payments or reviews to this grain for summing.
CREATE OR REPLACE VIEW mart.item_fact AS
SELECT i.order_id, i.order_item_id, i.product_id, i.seller_id,
 CAST(o.order_purchase_timestamp AS DATE) AS order_date,
 CAST(DATE_TRUNC('month',o.order_purchase_timestamp) AS DATE) AS order_month,
 o.order_status, c.customer_state, s.seller_state,
 COALESCE(t.product_category_name_english,p.product_category_name,'unknown') AS category,
 i.price AS merchandise_value,i.freight_value
FROM raw.order_items i JOIN raw.orders o ON o.order_id=i.order_id
JOIN raw.customers c ON c.customer_id=o.customer_id
JOIN raw.sellers s ON s.seller_id=i.seller_id
JOIN raw.products p ON p.product_id=i.product_id
LEFT JOIN raw.category_translation t ON p.product_category_name=t.product_category_name;

-- Analysis focuses on complete calendar months, excluding sparsely populated edges.
CREATE OR REPLACE VIEW mart.monthly_kpis AS
WITH m AS (
 SELECT order_month, COUNT(*) AS orders, SUM(delivered_flag) AS delivered_orders,
 SUM(failed_flag) AS failed_orders,
 SUM(CASE WHEN delivered_flag=1 THEN merchandise_value ELSE 0 END) AS delivered_gmv_brl,
 SUM(CASE WHEN delivered_flag=1 THEN freight_value ELSE 0 END) AS delivered_freight_brl,
 COUNT(late_flag) AS sla_orders, SUM(late_flag) AS late_orders,
 AVG(delivery_days) AS avg_delivery_days, AVG(review_score) AS avg_review_score
 FROM mart.order_fact WHERE order_date>=DATE '2017-01-01' AND order_date<DATE '2018-09-01'
 GROUP BY order_month
)
SELECT *,
 ROUND(delivered_gmv_brl/NULLIF(delivered_orders,0),2) AS delivered_aov_brl,
 ROUND(100.0*failed_orders/NULLIF(orders,0),2) AS failed_pct,
 ROUND(100.0*late_orders/NULLIF(sla_orders,0),2) AS late_pct,
 ROUND(100.0*(delivered_gmv_brl/NULLIF(LAG(delivered_gmv_brl) OVER (ORDER BY order_month),0)-1),2) AS gmv_mom_pct
FROM m;

CREATE OR REPLACE VIEW mart.category_kpis AS
WITH c AS (
 SELECT category, SUM(merchandise_value) AS gmv_brl,
 SUM(freight_value) AS freight_brl, COUNT(*) AS units,
 COUNT(DISTINCT order_id) AS orders,COUNT(DISTINCT seller_id) AS sellers
 FROM mart.item_fact WHERE order_status='delivered'
 AND order_date>=DATE '2017-01-01' AND order_date<DATE '2018-09-01'
 GROUP BY category
), ranked AS (
 SELECT *, SUM(gmv_brl) OVER() AS total_gmv,
 COALESCE(SUM(gmv_brl) OVER (ORDER BY gmv_brl DESC,category ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING),0) AS cumulative_before
 FROM c
)
SELECT category,gmv_brl,freight_brl,units,orders,sellers,
 ROUND(100.0*gmv_brl/NULLIF(total_gmv,0),2) AS gmv_share_pct,
 CASE WHEN cumulative_before/NULLIF(total_gmv,0)<0.8 THEN 'A'
      WHEN cumulative_before/NULLIF(total_gmv,0)<0.95 THEN 'B' ELSE 'C' END AS abc_class
FROM ranked;
