-- ============================================================================
-- RetailIQ: 01_sales_analytics.sql (Queries Q01 - Q18)
-- Purpose : Sales, revenue, margin, growth, Pareto, and product search analytics.
-- ============================================================================

-- Q01: Overall Recognized Revenue, Net Product Sales, Discounts, Tax, and Shipping
SELECT
    COUNT(*) AS total_valid_orders,
    SUM(subtotal_amount) AS gross_merchandise_value,
    SUM(discount_amount) AS total_discounts,
    SUM(subtotal_amount - discount_amount) AS net_product_revenue,
    SUM(tax_amount) AS total_tax_collected,
    SUM(shipping_cost) AS total_shipping_billed,
    SUM(total_amount) AS total_recognized_revenue,
    ROUND(AVG(total_amount), 2) AS avg_order_value
FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered');

-- Q02: Monthly Revenue, Orders, and Average Order Value
SELECT
    DATE_TRUNC('month', order_date)::date AS sales_month,
    COUNT(*) AS order_count,
    SUM(total_amount) AS monthly_revenue,
    ROUND(AVG(total_amount), 2) AS avg_order_value
FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY DATE_TRUNC('month', order_date)::date
ORDER BY sales_month;

-- Q03: Yearly Revenue Summary with Conditional Status Breakdown (FILTER)
SELECT
    EXTRACT(YEAR FROM order_date)::int AS sales_year,
    COUNT(*) FILTER (WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')) AS valid_orders,
    COUNT(*) FILTER (WHERE order_status = 'cancelled') AS cancelled_orders,
    COUNT(*) FILTER (WHERE order_status = 'refunded') AS refunded_orders,
    SUM(total_amount) FILTER (WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')) AS recognized_revenue,
    SUM(total_amount) FILTER (WHERE order_status = 'refunded') AS refunded_order_value
FROM retail.orders
GROUP BY EXTRACT(YEAR FROM order_date)::int
ORDER BY sales_year;

-- Q04: Daily Sales Trends (Last 90 Days) with 7-Day Moving Average
WITH daily AS (
    SELECT
        DATE_TRUNC('day', order_date)::date AS sales_date,
        COUNT(*) AS orders_cnt,
        SUM(total_amount) AS daily_revenue
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
      AND order_date >= NOW() - INTERVAL '90 days'
    GROUP BY DATE_TRUNC('day', order_date)::date
)
SELECT
    sales_date,
    orders_cnt,
    daily_revenue,
    ROUND(AVG(daily_revenue) OVER (ORDER BY sales_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS ma_7d_revenue,
    SUM(daily_revenue) OVER (ORDER BY sales_date ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_90d_revenue
FROM daily
ORDER BY sales_date;

-- Q05: Month-over-Month (MoM) Revenue Growth Percentage using LAG()
WITH monthly AS (
    SELECT
        DATE_TRUNC('month', order_date)::date AS rev_month,
        SUM(total_amount) AS revenue
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY DATE_TRUNC('month', order_date)::date
)
SELECT
    rev_month,
    revenue,
    LAG(revenue) OVER (ORDER BY rev_month) AS prev_month_revenue,
    ROUND(((revenue - LAG(revenue) OVER (ORDER BY rev_month))
           / NULLIF(LAG(revenue) OVER (ORDER BY rev_month), 0)) * 100.0, 2) AS mom_growth_pct
FROM monthly
ORDER BY rev_month;

-- Q06: Year-over-Year (YoY) Monthly Revenue Growth using LAG(..., 12)
WITH monthly AS (
    SELECT
        DATE_TRUNC('month', order_date)::date AS rev_month,
        SUM(total_amount) AS revenue
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY DATE_TRUNC('month', order_date)::date
)
SELECT
    rev_month,
    revenue AS current_revenue,
    LAG(revenue, 12) OVER (ORDER BY rev_month) AS prior_year_revenue,
    ROUND(((revenue - LAG(revenue, 12) OVER (ORDER BY rev_month))
           / NULLIF(LAG(revenue, 12) OVER (ORDER BY rev_month), 0)) * 100.0, 2) AS yoy_growth_pct
FROM monthly
ORDER BY rev_month;

-- Q07: Gross Profit & Gross Margin by Month (avoiding double counting via order_items)
SELECT
    DATE_TRUNC('month', o.order_date)::date AS rev_month,
    SUM(oi.quantity * (oi.unit_price - (oi.discount_amount / oi.quantity))) AS net_item_sales,
    SUM(oi.quantity * oi.unit_cost) AS total_cogs,
    SUM(oi.quantity * (oi.unit_price - oi.unit_cost) - oi.discount_amount) AS gross_profit,
    ROUND(
        (SUM(oi.quantity * (oi.unit_price - oi.unit_cost) - oi.discount_amount)
         / NULLIF(SUM(oi.quantity * oi.unit_price - oi.discount_amount), 0)) * 100.0, 2
    ) AS gross_margin_pct
FROM retail.order_items oi
JOIN retail.orders o ON o.order_id = oi.order_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY DATE_TRUNC('month', o.order_date)::date
ORDER BY rev_month;

-- Q08: Hierarchical Category Revenue Rollup using Recursive CTE
WITH RECURSIVE cat_tree AS (
    SELECT category_id, parent_category_id, category_name, category_name::text AS full_path, 0 AS depth
    FROM retail.categories
    WHERE parent_category_id IS NULL
    UNION ALL
    SELECT c.category_id, c.parent_category_id, c.category_name,
           ct.full_path || ' > ' || c.category_name, ct.depth + 1
    FROM retail.categories c
    JOIN cat_tree ct ON ct.category_id = c.parent_category_id
)
SELECT
    ct.full_path,
    COUNT(DISTINCT oi.order_id) AS orders_cnt,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.line_total) AS category_revenue,
    ROUND(SUM(oi.line_total) / SUM(SUM(oi.line_total)) OVER () * 100.0, 2) AS revenue_share_pct
FROM cat_tree ct
JOIN retail.products p ON p.category_id = ct.category_id
JOIN retail.order_items oi ON oi.product_id = p.product_id
JOIN retail.orders o ON o.order_id = oi.order_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY ct.full_path
ORDER BY category_revenue DESC;

-- Q09: Revenue by Geographical Region and Year (ROLLUP)
SELECT
    COALESCE(ca.region, 'ALL REGIONS') AS region,
    COALESCE(EXTRACT(YEAR FROM o.order_date)::text, 'ALL YEARS') AS sales_year,
    COUNT(DISTINCT o.order_id) AS orders_cnt,
    SUM(o.total_amount) AS total_revenue
FROM retail.orders o
JOIN retail.customer_addresses ca ON ca.address_id = o.shipping_address_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY ROLLUP (ca.region, EXTRACT(YEAR FROM o.order_date)::text)
ORDER BY region, sales_year;

-- Q10: Top 10 Best-Selling Products by Revenue
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    c.category_name,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.line_total) AS total_revenue,
    RANK() OVER (ORDER BY SUM(oi.line_total) DESC) AS revenue_rank
FROM retail.order_items oi
JOIN retail.orders o ON o.order_id = oi.order_id
JOIN retail.products p ON p.product_id = oi.product_id
JOIN retail.categories c ON c.category_id = p.category_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY p.product_id, p.sku, p.product_name, c.category_name
ORDER BY total_revenue DESC
LIMIT 10;

-- Q11: Lowest Performing Active Products (including zero-sales products via LEFT JOIN)
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    c.category_name,
    COALESCE(SUM(oi.quantity), 0) AS units_sold,
    COALESCE(SUM(oi.line_total), 0.00) AS total_revenue
FROM retail.products p
JOIN retail.categories c ON c.category_id = p.category_id
LEFT JOIN retail.order_items oi ON oi.product_id = p.product_id
LEFT JOIN retail.orders o
    ON o.order_id = oi.order_id
   AND o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
WHERE p.is_active = TRUE
GROUP BY p.product_id, p.sku, p.product_name, c.category_name
ORDER BY total_revenue ASC, units_sold ASC
LIMIT 15;

-- Q12: Discount Impact Analysis (Discounted vs Full-Price Line Items)
SELECT
    CASE WHEN oi.discount_amount > 0 THEN 'Discounted' ELSE 'Full Price' END AS pricing_type,
    COUNT(*) AS line_item_count,
    SUM(oi.quantity) AS total_units,
    SUM(oi.unit_price * oi.quantity) AS gross_list_value,
    SUM(oi.discount_amount) AS total_discount_given,
    SUM(oi.line_total) AS net_billed_revenue,
    ROUND(AVG(oi.discount_amount / NULLIF(oi.unit_price * oi.quantity, 0)) * 100.0, 2) AS avg_discount_pct
FROM retail.order_items oi
JOIN retail.orders o ON o.order_id = oi.order_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY CASE WHEN oi.discount_amount > 0 THEN 'Discounted' ELSE 'Full Price' END;

-- Q13: Seasonal Sales Trends by Quarter and Month-of-Year
SELECT
    EXTRACT(QUARTER FROM order_date)::int AS quarter_num,
    TO_CHAR(order_date, 'Mon') AS month_name,
    EXTRACT(MONTH FROM order_date)::int AS month_num,
    COUNT(*) AS orders_cnt,
    SUM(total_amount) AS total_revenue,
    ROUND(AVG(total_amount), 2) AS avg_order_value
FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY EXTRACT(QUARTER FROM order_date)::int, TO_CHAR(order_date, 'Mon'), EXTRACT(MONTH FROM order_date)::int
ORDER BY month_num;

-- Q14: Pareto (80/20) Product Revenue Concentration Analysis
WITH prod_rev AS (
    SELECT
        p.product_id,
        p.sku,
        p.product_name,
        SUM(oi.line_total) AS revenue
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    JOIN retail.products p ON p.product_id = oi.product_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY p.product_id, p.sku, p.product_name
),
pareto AS (
    SELECT
        *,
        SUM(revenue) OVER (ORDER BY revenue DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_rev,
        SUM(revenue) OVER () AS total_rev
    FROM prod_rev
)
SELECT
    product_id,
    sku,
    product_name,
    revenue,
    ROUND((running_rev / NULLIF(total_rev, 0)) * 100.0, 2) AS cumulative_rev_pct,
    CASE WHEN (running_rev / NULLIF(total_rev, 0)) <= 0.80 THEN 'Top 80% Core' ELSE 'Long Tail 20%' END AS pareto_tier
FROM pareto
ORDER BY revenue DESC
LIMIT 30;

-- Q15: Multi-Dimensional Sales Cube by Region and Customer Tier (CUBE)
SELECT
    COALESCE(ca.region, 'ALL') AS region,
    COALESCE(c.customer_tier, 'ALL') AS customer_tier,
    COUNT(DISTINCT o.order_id) AS orders_cnt,
    SUM(o.total_amount) AS revenue
FROM retail.orders o
JOIN retail.customers c ON c.customer_id = o.customer_id
JOIN retail.customer_addresses ca ON ca.address_id = o.shipping_address_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY CUBE (ca.region, c.customer_tier)
ORDER BY region, customer_tier;

-- Q16: Grouping Sets Summary across Brand and Category (GROUPING SETS)
SELECT
    c.category_name,
    p.brand,
    SUM(oi.line_total) AS revenue,
    SUM(oi.quantity) AS units_sold
FROM retail.order_items oi
JOIN retail.orders o ON o.order_id = oi.order_id
JOIN retail.products p ON p.product_id = oi.product_id
JOIN retail.categories c ON c.category_id = p.category_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY GROUPING SETS ((c.category_name), (p.brand), ())
ORDER BY revenue DESC NULLS LAST
LIMIT 25;

-- Q17: Product Sales by JSONB Attributes (Eco-Certified & Edition)
SELECT
    (p.attributes->>'eco_certified')::boolean AS is_eco_certified,
    p.attributes->>'edition' AS product_edition,
    COUNT(DISTINCT p.product_id) AS sku_count,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.line_total) AS total_revenue
FROM retail.products p
JOIN retail.order_items oi ON oi.product_id = p.product_id
JOIN retail.orders o ON o.order_id = oi.order_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY (p.attributes->>'eco_certified')::boolean, p.attributes->>'edition'
ORDER BY total_revenue DESC;

-- Q18: Full-Text Search Revenue Lookup for "smart wireless" Products
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    p.brand,
    ts_rank(p.search_vector, websearch_to_tsquery('english', 'smart OR wireless')) AS search_rank,
    COALESCE(SUM(oi.line_total), 0.00) AS total_revenue
FROM retail.products p
LEFT JOIN retail.order_items oi ON oi.product_id = p.product_id
LEFT JOIN retail.orders o
    ON o.order_id = oi.order_id
   AND o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
WHERE p.search_vector @@ websearch_to_tsquery('english', 'smart OR wireless')
GROUP BY p.product_id, p.sku, p.product_name, p.brand, p.search_vector
ORDER BY search_rank DESC, total_revenue DESC
LIMIT 20;
