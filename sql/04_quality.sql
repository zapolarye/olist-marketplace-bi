-- All expected zero. These checks detect data fan-out, loss and referential errors.
SELECT 'order_fact_duplicate_ids' AS check_name,COUNT(*)-COUNT(DISTINCT order_id) AS failures FROM mart.order_fact
UNION ALL SELECT 'order_fact_row_difference',ABS((SELECT COUNT(*) FROM raw.orders)-(SELECT COUNT(*) FROM mart.order_fact))
UNION ALL SELECT 'item_fact_row_difference',ABS((SELECT COUNT(*) FROM raw.order_items)-(SELECT COUNT(*) FROM mart.item_fact))
UNION ALL SELECT 'item_gmv_reconciliation_cents', CAST(ABS((SELECT SUM(price) FROM raw.order_items)-(SELECT SUM(merchandise_value) FROM mart.order_fact))*100 AS BIGINT)
UNION ALL SELECT 'missing_order_customer', COUNT(*) FROM raw.orders o LEFT JOIN raw.customers c ON o.customer_id=c.customer_id WHERE c.customer_id IS NULL
UNION ALL SELECT 'orphan_item_order', COUNT(*) FROM raw.order_items i LEFT JOIN raw.orders o ON i.order_id=o.order_id WHERE o.order_id IS NULL
UNION ALL SELECT 'invalid_price_or_freight',COUNT(*) FROM raw.order_items WHERE price<0 OR freight_value<0;
