-- ============================================================================
-- RetailIQ: optimization/baseline_queries.sql
-- Purpose : 10 benchmark queries BEFORE optimization / using unindexed or
--           unoptimized patterns (executed with EXPLAIN (ANALYZE, BUFFERS)).
-- ============================================================================

-- B01: Customer order history lookup (baseline: sequential scan when index disabled)
BEGIN;
SET LOCAL enable_indexscan = off;
SET LOCAL enable_bitmapscan = off;
SET LOCAL enable_indexonlyscan = off;

EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_number, order_date, total_amount, order_status
FROM retail.orders
WHERE customer_id = 42
ORDER BY order_date DESC;

-- B02: 90-day valid orders revenue aggregation (raw scan)
EXPLAIN (ANALYZE, BUFFERS)
SELECT DATE_TRUNC('day', order_date)::date AS dt, COUNT(*), SUM(total_amount)
FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
  AND order_date >= NOW() - INTERVAL '90 days'
GROUP BY 1
ORDER BY 1;

-- B03: Order-item join for product revenue (without covering index)
EXPLAIN (ANALYZE, BUFFERS)
SELECT oi.product_id, SUM(oi.quantity) AS units, SUM(oi.line_total) AS rev
FROM retail.order_items oi
JOIN retail.orders o ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
  AND o.order_date >= NOW() - INTERVAL '180 days'
GROUP BY oi.product_id
ORDER BY rev DESC
LIMIT 20;

-- B04: Full-text product search (ILIKE baseline without tsvector/GIN)
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, sku, product_name, unit_price
FROM retail.products
WHERE product_name ILIKE '%Smart%'
   OR description ILIKE '%wireless%';

-- B05: JSONB attribute filter (eco_certified = true, edition = limited)
EXPLAIN (ANALYZE, BUFFERS)
SELECT product_id, sku, product_name
FROM retail.products
WHERE attributes->>'eco_certified' = 'true'
  AND attributes->>'edition' = 'limited';

-- B06: Open stock alerts lookup
EXPLAIN (ANALYZE, BUFFERS)
SELECT warehouse_id, product_id, current_available
FROM retail.stock_alerts
WHERE alert_status = 'open' AND warehouse_id = 1;

-- B07: Monthly revenue summary via live view (re-aggregates 300k order_items)
ROLLBACK;

EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM analytics.monthly_revenue_summary
ORDER BY revenue_month DESC;

-- B08: Customer RFM segmentation via live view
EXPLAIN (ANALYZE, BUFFERS)
SELECT rfm_segment, COUNT(*), SUM(monetary)
FROM analytics.customer_rfm_segments
GROUP BY rfm_segment;

-- B09: Single-month order scan on unpartitioned retail.orders
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*), SUM(total_amount)
FROM retail.orders
WHERE order_date >= DATE '2025-11-01'
  AND order_date <  DATE '2025-12-01';

-- B10: Correlated subquery for customers above average order count
EXPLAIN (ANALYZE, BUFFERS)
SELECT c.customer_id, c.customer_code
FROM retail.customers c
WHERE (
    SELECT COUNT(*) FROM retail.orders o
    WHERE o.customer_id = c.customer_id
      AND o.order_status = 'delivered'
) > 15;
