-- ============================================================================
-- RetailIQ: 01_analytical_views.sql
-- Purpose : Reusable analytical views and executive KPI dashboard view.
-- Metric Definitions:
--   * Recognized Revenue: orders with status IN ('confirmed','processing','shipped','delivered')
--   * Excluded from Gross Revenue: 'cancelled' and 'pending' orders
--   * Net Revenue: Recognized Revenue - Approved/Refunded Return Amounts
-- ============================================================================

-- 1. Daily Sales Summary
CREATE OR REPLACE VIEW analytics.daily_sales_summary AS
SELECT
    DATE_TRUNC('day', o.order_date)::date AS sales_date,
    COUNT(DISTINCT o.order_id) AS total_orders,
    COUNT(DISTINCT o.customer_id) AS unique_customers,
    SUM(o.subtotal_amount) AS gross_subtotal,
    SUM(o.discount_amount) AS total_discounts,
    SUM(o.tax_amount) AS total_tax,
    SUM(o.shipping_cost) AS total_shipping,
    SUM(o.total_amount) AS gross_revenue,
    ROUND(AVG(o.total_amount), 2) AS avg_order_value
FROM retail.orders o
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY DATE_TRUNC('day', o.order_date)::date;

-- 2. Monthly Revenue Summary (with Gross Profit & Margin)
CREATE OR REPLACE VIEW analytics.monthly_revenue_summary AS
WITH order_cogs AS (
    SELECT
        oi.order_id,
        SUM(oi.quantity * oi.unit_cost) AS total_cogs,
        SUM(oi.quantity) AS total_units
    FROM retail.order_items oi
    GROUP BY oi.order_id
)
SELECT
    DATE_TRUNC('month', o.order_date)::date AS revenue_month,
    COUNT(DISTINCT o.order_id) AS total_orders,
    COUNT(DISTINCT o.customer_id) AS active_customers,
    SUM(oc.total_units) AS units_sold,
    SUM(o.subtotal_amount - o.discount_amount) AS net_product_revenue,
    SUM(o.total_amount) AS gross_revenue,
    SUM(oc.total_cogs) AS total_cogs,
    SUM(o.subtotal_amount - o.discount_amount) - SUM(oc.total_cogs) AS gross_profit,
    ROUND(
        ((SUM(o.subtotal_amount - o.discount_amount) - SUM(oc.total_cogs))
         / NULLIF(SUM(o.subtotal_amount - o.discount_amount), 0)) * 100.0, 2
    ) AS gross_margin_pct,
    ROUND(AVG(o.total_amount), 2) AS avg_order_value
FROM retail.orders o
JOIN order_cogs oc ON oc.order_id = o.order_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY DATE_TRUNC('month', o.order_date)::date;

-- 3. Product Performance
CREATE OR REPLACE VIEW analytics.product_performance AS
WITH prod_sales AS (
    SELECT
        oi.product_id,
        COUNT(DISTINCT oi.order_id) AS order_count,
        SUM(oi.quantity) AS units_sold,
        SUM(oi.line_total) AS gross_revenue,
        SUM(oi.quantity * oi.unit_cost) AS total_cogs,
        SUM(oi.discount_amount) AS total_discount
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY oi.product_id
),
prod_returns AS (
    SELECT
        oi.product_id,
        SUM(ri.quantity_returned) AS units_returned,
        SUM(ri.refund_amount) AS total_refunds
    FROM retail.return_items ri
    JOIN retail.returns r ON r.return_id = ri.return_id
    JOIN retail.order_items oi ON oi.order_item_id = ri.order_item_id
    WHERE r.return_status = 'refunded'
    GROUP BY oi.product_id
),
prod_reviews AS (
    SELECT
        product_id,
        COUNT(*) AS review_count,
        ROUND(AVG(rating)::numeric, 2) AS avg_rating
    FROM retail.reviews
    GROUP BY product_id
)
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    c.category_name,
    p.brand,
    p.unit_cost,
    p.unit_price,
    COALESCE(ps.order_count, 0) AS order_count,
    COALESCE(ps.units_sold, 0) AS units_sold,
    COALESCE(ps.gross_revenue, 0.00) AS gross_revenue,
    COALESCE(ps.total_cogs, 0.00) AS total_cogs,
    COALESCE(ps.gross_revenue, 0.00) - COALESCE(ps.total_cogs, 0.00) AS gross_profit,
    COALESCE(pr.units_returned, 0) AS units_returned,
    COALESCE(pr.total_refunds, 0.00) AS total_refunds,
    ROUND(COALESCE(pr.units_returned, 0)::numeric / NULLIF(ps.units_sold, 0) * 100.0, 2) AS return_rate_pct,
    COALESCE(prv.review_count, 0) AS review_count,
    prv.avg_rating
FROM retail.products p
JOIN retail.categories c ON c.category_id = p.category_id
LEFT JOIN prod_sales ps ON ps.product_id = p.product_id
LEFT JOIN prod_returns pr ON pr.product_id = p.product_id
LEFT JOIN prod_reviews prv ON prv.product_id = p.product_id;

-- 4. Customer Purchase Summary
CREATE OR REPLACE VIEW analytics.customer_purchase_summary AS
WITH cust_orders AS (
    SELECT
        o.customer_id,
        COUNT(*) FILTER (WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')) AS valid_orders,
        COUNT(*) FILTER (WHERE o.order_status = 'cancelled') AS cancelled_orders,
        COUNT(*) FILTER (WHERE o.order_status = 'refunded') AS refunded_orders,
        COALESCE(SUM(o.total_amount) FILTER (WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')), 0.00) AS gross_spend,
        MIN(o.order_date) FILTER (WHERE o.order_status NOT IN ('cancelled')) AS first_order_date,
        MAX(o.order_date) FILTER (WHERE o.order_status NOT IN ('cancelled')) AS last_order_date
    FROM retail.orders o
    GROUP BY o.customer_id
),
cust_refunds AS (
    SELECT
        customer_id,
        COALESCE(SUM(refund_amount), 0.00) AS total_refunds
    FROM retail.returns
    WHERE return_status = 'refunded'
    GROUP BY customer_id
)
SELECT
    c.customer_id,
    c.customer_code,
    c.first_name || ' ' || c.last_name AS full_name,
    c.customer_tier,
    COALESCE(co.valid_orders, 0) AS valid_orders,
    COALESCE(co.cancelled_orders, 0) AS cancelled_orders,
    COALESCE(co.refunded_orders, 0) AS refunded_orders,
    COALESCE(co.gross_spend, 0.00) AS gross_spend,
    COALESCE(cr.total_refunds, 0.00) AS total_refunds,
    GREATEST(COALESCE(co.gross_spend, 0.00) - COALESCE(cr.total_refunds, 0.00), 0.00) AS net_lifetime_value,
    ROUND(COALESCE(co.gross_spend, 0.00) / NULLIF(co.valid_orders, 0), 2) AS avg_order_value,
    co.first_order_date,
    co.last_order_date,
    EXTRACT(DAY FROM (NOW() - co.last_order_date))::int AS days_since_last_order
FROM retail.customers c
LEFT JOIN cust_orders co ON co.customer_id = c.customer_id
LEFT JOIN cust_refunds cr ON cr.customer_id = c.customer_id;

-- 5. Warehouse Stock Summary
CREATE OR REPLACE VIEW analytics.warehouse_stock_summary AS
SELECT
    w.warehouse_id,
    w.warehouse_code,
    w.warehouse_name,
    w.region,
    COUNT(i.product_id) AS sku_count,
    COALESCE(SUM(i.quantity_on_hand), 0) AS total_units_on_hand,
    COALESCE(SUM(i.quantity_reserved), 0) AS total_units_reserved,
    COALESCE(SUM(i.quantity_on_hand - i.quantity_reserved), 0) AS total_units_available,
    COUNT(*) FILTER (WHERE (i.quantity_on_hand - i.quantity_reserved) = 0) AS out_of_stock_skus,
    COUNT(*) FILTER (WHERE (i.quantity_on_hand - i.quantity_reserved) BETWEEN 1 AND i.reorder_level) AS low_stock_skus,
    ROUND(COALESCE(SUM(i.quantity_on_hand * p.unit_cost), 0.00), 2) AS inventory_cost_value,
    ROUND(COALESCE(SUM(i.quantity_on_hand * p.unit_price), 0.00), 2) AS inventory_retail_value
FROM retail.warehouses w
LEFT JOIN retail.inventory i ON i.warehouse_id = w.warehouse_id
LEFT JOIN retail.products p ON p.product_id = i.product_id
GROUP BY w.warehouse_id, w.warehouse_code, w.warehouse_name, w.region;

-- 6. Supplier Performance
CREATE OR REPLACE VIEW analytics.supplier_performance AS
WITH sup_products AS (
    SELECT
        ps.supplier_id,
        COUNT(DISTINCT ps.product_id) AS products_supplied,
        COUNT(DISTINCT ps.product_id) FILTER (WHERE ps.is_primary) AS primary_products,
        ROUND(AVG(ps.supply_cost), 2) AS avg_supply_cost,
        ROUND(AVG(ps.lead_time_days), 1) AS avg_product_lead_time
    FROM retail.product_suppliers ps
    GROUP BY ps.supplier_id
),
sup_sales AS (
    SELECT
        ps.supplier_id,
        SUM(oi.quantity) AS units_sold,
        SUM(oi.line_total) AS revenue_generated
    FROM retail.product_suppliers ps
    JOIN retail.order_items oi ON oi.product_id = ps.product_id
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE ps.is_primary = TRUE
      AND o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY ps.supplier_id
)
SELECT
    s.supplier_id,
    s.supplier_code,
    s.supplier_name,
    s.country_code,
    s.lead_time_days,
    s.reliability_score,
    COALESCE(sp.products_supplied, 0) AS products_supplied,
    COALESCE(sp.primary_products, 0) AS primary_products,
    COALESCE(sp.avg_supply_cost, 0.00) AS avg_supply_cost,
    COALESCE(ss.units_sold, 0) AS primary_units_sold,
    COALESCE(ss.revenue_generated, 0.00) AS primary_revenue_generated
FROM retail.suppliers s
LEFT JOIN sup_products sp ON sp.supplier_id = s.supplier_id
LEFT JOIN sup_sales ss ON ss.supplier_id = s.supplier_id;

-- 7. Payment Summary
CREATE OR REPLACE VIEW analytics.payment_summary AS
SELECT
    payment_method,
    COUNT(*) AS total_attempts,
    COUNT(*) FILTER (WHERE payment_status = 'completed') AS completed_count,
    COUNT(*) FILTER (WHERE payment_status = 'failed') AS failed_count,
    COUNT(*) FILTER (WHERE payment_status IN ('refunded', 'partially_refunded')) AS refunded_count,
    ROUND(
        COUNT(*) FILTER (WHERE payment_status = 'completed')::numeric / NULLIF(COUNT(*), 0) * 100.0, 2
    ) AS success_rate_pct,
    COALESCE(SUM(amount) FILTER (WHERE payment_status = 'completed'), 0.00) AS completed_volume,
    COALESCE(SUM(amount) FILTER (WHERE payment_status IN ('refunded', 'partially_refunded')), 0.00) AS refunded_volume,
    ROUND(AVG(amount) FILTER (WHERE payment_status = 'completed'), 2) AS avg_ticket_size
FROM retail.payments
GROUP BY payment_method;

-- 8. Customer RFM Segments View
CREATE OR REPLACE VIEW analytics.customer_rfm_segments AS
WITH base_rfm AS (
    SELECT
        c.customer_id,
        c.customer_code,
        c.first_name || ' ' || c.last_name AS full_name,
        COALESCE(EXTRACT(DAY FROM (NOW() - MAX(o.order_date)))::int, 9999) AS recency_days,
        COUNT(o.order_id) AS frequency,
        COALESCE(SUM(o.total_amount), 0.00) AS monetary
    FROM retail.customers c
    LEFT JOIN retail.orders o
        ON o.customer_id = c.customer_id
       AND o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY c.customer_id, c.customer_code, c.first_name, c.last_name
),
rfm_scores AS (
    SELECT
        *,
        NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,
        NTILE(5) OVER (ORDER BY frequency ASC)     AS f_score,
        NTILE(5) OVER (ORDER BY monetary ASC)      AS m_score
    FROM base_rfm
)
SELECT
    customer_id,
    customer_code,
    full_name,
    recency_days,
    frequency,
    monetary,
    r_score,
    f_score,
    m_score,
    (r_score::text || f_score::text || m_score::text) AS rfm_cell,
    CASE
        WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
        WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal Customers'
        WHEN r_score >= 4 AND f_score <= 2 THEN 'Recent Customers'
        WHEN r_score <= 2 AND f_score >= 4 THEN 'At Risk'
        WHEN r_score = 1 AND f_score <= 2 THEN 'Lost'
        ELSE 'Potential Loyalists'
    END AS rfm_segment
FROM rfm_scores;

-- 9. Executive Dashboard View (single-row KPI snapshot)
CREATE OR REPLACE VIEW analytics.v_executive_dashboard AS
WITH rev AS (
    SELECT
        COUNT(*) AS total_orders,
        COUNT(DISTINCT customer_id) AS active_customers,
        COALESCE(SUM(total_amount), 0.00) AS total_revenue,
        COALESCE(SUM(subtotal_amount - discount_amount), 0.00) AS net_product_sales,
        ROUND(AVG(total_amount), 2) AS avg_order_value
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
),
cogs AS (
    SELECT COALESCE(SUM(oi.quantity * oi.unit_cost), 0.00) AS total_cogs
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
),
ret AS (
    SELECT
        COALESCE(SUM(refund_amount), 0.00) AS total_refunds,
        COUNT(DISTINCT order_id) AS returned_orders
    FROM retail.returns
    WHERE return_status = 'refunded'
),
repeat_cust AS (
    SELECT
        COUNT(*) FILTER (WHERE cnt >= 2) AS repeat_buyers,
        COUNT(*) AS total_buyers
    FROM (
        SELECT customer_id, COUNT(*) AS cnt
        FROM retail.orders
        WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
        GROUP BY customer_id
    ) t
),
mom AS (
    SELECT
        SUM(total_amount) FILTER (WHERE DATE_TRUNC('month', order_date) = DATE_TRUNC('month', NOW() - INTERVAL '1 month')) AS prev_month_rev,
        SUM(total_amount) FILTER (WHERE DATE_TRUNC('month', order_date) = DATE_TRUNC('month', NOW() - INTERVAL '2 months')) AS two_months_ago_rev
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
),
top_cat AS (
    SELECT c.category_name
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    JOIN retail.products p ON p.product_id = oi.product_id
    JOIN retail.categories c ON c.category_id = p.category_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY c.category_name
    ORDER BY SUM(oi.line_total) DESC
    LIMIT 1
),
inv_shortage AS (
    SELECT COUNT(*) AS shortage_count
    FROM retail.inventory
    WHERE (quantity_on_hand - quantity_reserved) <= reorder_level
),
pay AS (
    SELECT ROUND(
        COUNT(*) FILTER (WHERE payment_status = 'completed')::numeric / NULLIF(COUNT(*), 0) * 100.0, 2
    ) AS payment_success_rate_pct
    FROM retail.payments
),
ship AS (
    SELECT ROUND(
        COUNT(*) FILTER (WHERE delivered_at IS NOT NULL AND delivered_at <= promised_delivery_at)::numeric
        / NULLIF(COUNT(*) FILTER (WHERE delivered_at IS NOT NULL), 0) * 100.0, 2
    ) AS on_time_shipment_rate_pct
    FROM retail.shipments
)
SELECT
    rev.total_revenue,
    (rev.total_revenue - ret.total_refunds) AS net_revenue,
    (rev.net_product_sales - cogs.total_cogs) AS gross_profit,
    rev.total_orders,
    rev.avg_order_value,
    rev.active_customers,
    ROUND(repeat_cust.repeat_buyers::numeric / NULLIF(repeat_cust.total_buyers, 0) * 100.0, 2) AS repeat_purchase_rate_pct,
    ROUND(((mom.prev_month_rev - mom.two_months_ago_rev) / NULLIF(mom.two_months_ago_rev, 0)) * 100.0, 2) AS monthly_revenue_growth_pct,
    top_cat.category_name AS top_performing_category,
    inv_shortage.shortage_count AS inventory_shortage_count,
    ROUND(ret.returned_orders::numeric / NULLIF(rev.total_orders, 0) * 100.0, 2) AS return_rate_pct,
    pay.payment_success_rate_pct,
    ship.on_time_shipment_rate_pct
FROM rev, cogs, ret, repeat_cust, mom, top_cat, inv_shortage, pay, ship;
