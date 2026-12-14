-- ============================================================================
-- RetailIQ: 06_return_analytics.sql (Queries Q58 - Q64)
-- Purpose : Return rates, refund leakage, net revenue reconciliation, and fraud flags.
-- ============================================================================

-- Q58: Return Rate by Product Category
WITH cat_sold AS (
    SELECT p.category_id, SUM(oi.quantity) AS units_sold, SUM(oi.line_total) AS gross_sales
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    JOIN retail.products p ON p.product_id = oi.product_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered', 'refunded')
    GROUP BY p.category_id
),
cat_ret AS (
    SELECT p.category_id, SUM(ri.quantity_returned) AS units_returned, SUM(ri.refund_amount) AS refund_total
    FROM retail.return_items ri
    JOIN retail.returns r ON r.return_id = ri.return_id
    JOIN retail.order_items oi ON oi.order_item_id = ri.order_item_id
    JOIN retail.products p ON p.product_id = oi.product_id
    WHERE r.return_status = 'refunded'
    GROUP BY p.category_id
)
SELECT
    c.category_name,
    COALESCE(cs.units_sold, 0) AS units_sold,
    COALESCE(cr.units_returned, 0) AS units_returned,
    ROUND(COALESCE(cr.units_returned, 0)::numeric / NULLIF(cs.units_sold, 0) * 100.0, 2) AS unit_return_rate_pct,
    COALESCE(cr.refund_total, 0.00) AS total_refunds
FROM retail.categories c
LEFT JOIN cat_sold cs ON cs.category_id = c.category_id
LEFT JOIN cat_ret cr ON cr.category_id = c.category_id
WHERE c.parent_category_id IS NOT NULL
ORDER BY unit_return_rate_pct DESC NULLS LAST;

-- Q59: Top 20 Products with Highest Return Rate (Minimum 20 Units Sold)
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    SUM(oi.quantity) AS units_sold,
    COALESCE(SUM(ri.quantity_returned), 0) AS units_returned,
    ROUND(COALESCE(SUM(ri.quantity_returned), 0)::numeric / NULLIF(SUM(oi.quantity), 0) * 100.0, 2) AS return_rate_pct
FROM retail.products p
JOIN retail.order_items oi ON oi.product_id = p.product_id
JOIN retail.orders o ON o.order_id = oi.order_id
LEFT JOIN retail.return_items ri ON ri.order_item_id = oi.order_item_id
WHERE o.order_status IN ('delivered', 'refunded')
GROUP BY p.product_id, p.sku, p.product_name
HAVING SUM(oi.quantity) >= 20
ORDER BY return_rate_pct DESC, units_returned DESC
LIMIT 20;

-- Q60: Monthly Gross Revenue vs Refunds vs Net Revenue
WITH monthly_gross AS (
    SELECT DATE_TRUNC('month', order_date)::date AS mth, SUM(total_amount) AS gross_rev
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered', 'refunded')
    GROUP BY DATE_TRUNC('month', order_date)::date
),
monthly_ref AS (
    SELECT DATE_TRUNC('month', processed_at)::date AS mth, SUM(refund_amount) AS ref_amt
    FROM retail.returns
    WHERE return_status = 'refunded' AND processed_at IS NOT NULL
    GROUP BY DATE_TRUNC('month', processed_at)::date
)
SELECT
    mg.mth AS revenue_month,
    mg.gross_rev,
    COALESCE(mr.ref_amt, 0.00) AS refund_amount,
    (mg.gross_rev - COALESCE(mr.ref_amt, 0.00)) AS net_revenue,
    ROUND(COALESCE(mr.ref_amt, 0.00) / NULLIF(mg.gross_rev, 0) * 100.0, 2) AS refund_leakage_pct
FROM monthly_gross mg
LEFT JOIN monthly_ref mr ON mr.mth = mg.mth
ORDER BY mg.mth;

-- Q61: Return Reasons Breakdown & Average Refund
SELECT
    return_reason,
    COUNT(*) AS return_count,
    SUM(refund_amount) AS total_refund_amount,
    ROUND(AVG(refund_amount), 2) AS avg_refund_amount,
    ROUND(COUNT(*)::numeric / SUM(COUNT(*)) OVER () * 100.0, 2) AS share_pct
FROM retail.returns
GROUP BY return_reason
ORDER BY return_count DESC;

-- Q62: Unusual Customer Refund Frequency (Customers with >= 3 Returns)
SELECT
    c.customer_id,
    c.customer_code,
    c.first_name || ' ' || c.last_name AS customer_name,
    COUNT(DISTINCT r.return_id) AS return_count,
    SUM(r.refund_amount) AS total_refunded,
    COUNT(DISTINCT o.order_id) AS total_orders,
    ROUND(COUNT(DISTINCT r.return_id)::numeric / NULLIF(COUNT(DISTINCT o.order_id), 0) * 100.0, 2) AS order_return_pct
FROM retail.customers c
JOIN retail.orders o ON o.customer_id = c.customer_id
JOIN retail.returns r ON r.order_id = o.order_id
GROUP BY c.customer_id, c.customer_code, c.first_name, c.last_name
HAVING COUNT(DISTINCT r.return_id) >= 3
ORDER BY return_count DESC, total_refunded DESC
LIMIT 25;

-- Q63: Returned Item Condition & Restock Recovery Rate
SELECT
    condition_status,
    COUNT(*) AS return_line_items,
    SUM(quantity_returned) AS units_returned,
    SUM(quantity_returned) FILTER (WHERE restocked) AS units_restocked,
    ROUND(
        SUM(quantity_returned) FILTER (WHERE restocked)::numeric / NULLIF(SUM(quantity_returned), 0) * 100.0, 2
    ) AS restock_recovery_pct
FROM retail.return_items
GROUP BY condition_status
ORDER BY units_returned DESC;

-- Q64: Average Days from Order Delivery to Return Request
SELECT
    r.return_reason,
    COUNT(*) AS returns_cnt,
    ROUND(AVG(EXTRACT(EPOCH FROM (r.requested_at - s.delivered_at)) / 86400.0)::numeric, 2) AS avg_days_to_return
FROM retail.returns r
JOIN retail.shipments s ON s.order_id = r.order_id
WHERE s.delivered_at IS NOT NULL
GROUP BY r.return_reason
ORDER BY avg_days_to_return;
