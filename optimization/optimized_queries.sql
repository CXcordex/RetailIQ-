-- ============================================================================
-- RetailIQ: optimization/optimized_queries.sql
-- Purpose : 10 optimized benchmark queries leveraging B-tree, partial,
--           covering (Index-Only Scan), GIN, partition pruning, MVs, and CTEs.
-- ============================================================================

-- O01: Customer order history lookup (Index Scan on idx_orders_customer_date)
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_number, order_date, total_amount, order_status
FROM retail.orders
WHERE customer_id = 42
ORDER BY order_date DESC;

-- O02: 90-day valid orders revenue aggregation (Partial + Covering Index Scan)
EXPLAIN (ANALYZE, BUFFERS)
SELECT DATE_TRUNC('day', order_date)::date AS dt, COUNT(*), SUM(total_amount)
FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
  AND order_date >= NOW() - INTERVAL '90 days'
GROUP BY 1
ORDER BY 1;

-- O03: Order-item join using Covering Index (idx_orders_status_date_covering + idx_order_items_order_covering)
EXPLAIN (ANALYZE, BUFFERS)
SELECT oi.product_id, SUM(oi.quantity) AS units, SUM(oi.line_total) AS rev
FROM retail.order_items oi
JOIN retail.orders o ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
  AND o.order_date >= NOW() - INTERVAL '180 days'
GROUP BY oi.product_id
ORDER BY rev DESC
LIMIT 20;

-- O04: Full-text product search using GIN index on search_vector
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, sku, product_name, unit_price
FROM retail.products
WHERE search_vector @@ to_tsquery('english', 'smart | wireless');

-- O05: JSONB containment query using GIN index (idx_products_attributes_gin)
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, sku, product_name
FROM retail.products
WHERE attributes @> '{"eco_certified": true, "edition": "limited"}'::jsonb;

-- O06: Open stock alerts using Partial Index (idx_stock_alerts_open_partial)
EXPLAIN (ANALYZE, BUFFERS)
SELECT warehouse_id, product_id, current_available
FROM retail.stock_alerts
WHERE alert_status = 'open' AND warehouse_id = 1;

-- O07: Monthly revenue summary via Materialized View
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM analytics.mv_monthly_revenue_summary
ORDER BY revenue_month DESC;

-- O08: Customer RFM segmentation via Materialized View
EXPLAIN (ANALYZE, BUFFERS)
SELECT rfm_segment, COUNT(*), SUM(monetary)
FROM analytics.mv_customer_rfm_segments
GROUP BY rfm_segment;

-- O09: Single-month order scan with Partition Pruning on analytics.fact_order_events
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*), SUM(total_amount)
FROM analytics.fact_order_events
WHERE event_month = DATE '2025-11-01';

-- O10: Set-based GROUP BY + HAVING rewrite replacing correlated subquery
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.customer_id, c.customer_code
FROM retail.orders o
JOIN retail.customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered'
GROUP BY o.customer_id, c.customer_code
HAVING COUNT(*) > 15;
