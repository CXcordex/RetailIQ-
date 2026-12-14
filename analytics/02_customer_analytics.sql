-- ============================================================================
-- RetailIQ: 02_customer_analytics.sql (Queries Q19 - Q30)
-- Purpose : Customer lifecycle, retention, churn, CLV, and behavioral analytics.
-- ============================================================================

-- Q19: Total Registered vs Active Purchasing Customers
SELECT
    COUNT(*) AS total_customers,
    COUNT(*) FILTER (WHERE is_active) AS active_accounts,
    COUNT(*) FILTER (WHERE EXISTS (
        SELECT 1 FROM retail.orders o
        WHERE o.customer_id = c.customer_id
          AND o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    )) AS purchasing_customers,
    COUNT(*) FILTER (WHERE NOT EXISTS (
        SELECT 1 FROM retail.orders o
        WHERE o.customer_id = c.customer_id
    )) AS never_ordered_customers
FROM retail.customers c;

-- Q20: Monthly New vs Returning Customers
WITH first_buy AS (
    SELECT customer_id, DATE_TRUNC('month', MIN(order_date))::date AS first_month
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY customer_id
)
SELECT
    DATE_TRUNC('month', o.order_date)::date AS order_month,
    COUNT(DISTINCT o.customer_id) FILTER (WHERE DATE_TRUNC('month', o.order_date)::date = fb.first_month) AS new_customers,
    COUNT(DISTINCT o.customer_id) FILTER (WHERE DATE_TRUNC('month', o.order_date)::date > fb.first_month) AS returning_customers,
    COUNT(DISTINCT o.customer_id) AS total_active_customers
FROM retail.orders o
JOIN first_buy fb ON fb.customer_id = o.customer_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY DATE_TRUNC('month', o.order_date)::date
ORDER BY order_month;

-- Q21: Repeat Purchase Rate & Average Purchase Frequency
WITH cust_counts AS (
    SELECT customer_id, COUNT(*) AS order_cnt
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS total_buyers,
    COUNT(*) FILTER (WHERE order_cnt >= 2) AS repeat_buyers,
    ROUND(COUNT(*) FILTER (WHERE order_cnt >= 2)::numeric / NULLIF(COUNT(*), 0) * 100.0, 2) AS repeat_purchase_rate_pct,
    ROUND(AVG(order_cnt), 2) AS avg_purchase_frequency
FROM cust_counts;

-- Q22: Customer Churn Indicators (Days Since Last Order & Drop in Activity)
WITH cust_recency AS (
    SELECT
        c.customer_id,
        c.customer_code,
        c.customer_tier,
        COUNT(o.order_id) AS total_orders,
        MAX(o.order_date) AS last_order_at,
        EXTRACT(DAY FROM (NOW() - MAX(o.order_date)))::int AS days_inactive
    FROM retail.customers c
    JOIN retail.orders o ON o.customer_id = c.customer_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY c.customer_id, c.customer_code, c.customer_tier
)
SELECT
    CASE
        WHEN days_inactive <= 30 THEN 'Active (0-30d)'
        WHEN days_inactive <= 90 THEN 'Warm (31-90d)'
        WHEN days_inactive <= 180 THEN 'At Risk (91-180d)'
        ELSE 'Churned (>180d)'
    END AS churn_bucket,
    COUNT(*) AS customer_count,
    ROUND(AVG(total_orders), 2) AS avg_historical_orders
FROM cust_recency
GROUP BY 1
ORDER BY MIN(days_inactive);

-- Q23: Top 20 Highest-Spending Customers with DENSE_RANK()
SELECT
    c.customer_id,
    c.customer_code,
    c.first_name || ' ' || c.last_name AS customer_name,
    c.customer_tier,
    COUNT(o.order_id) AS order_count,
    SUM(o.total_amount) AS gross_spend,
    DENSE_RANK() OVER (ORDER BY SUM(o.total_amount) DESC) AS spend_rank
FROM retail.customers c
JOIN retail.orders o ON o.customer_id = c.customer_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY c.customer_id, c.customer_code, c.first_name, c.last_name, c.customer_tier
ORDER BY spend_rank
LIMIT 20;

-- Q24: Average Time Between Customer Purchases using LAG()
WITH ordered_dates AS (
    SELECT
        customer_id,
        order_date,
        LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date) AS prev_order_date
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
)
SELECT
    ROUND(AVG(EXTRACT(EPOCH FROM (order_date - prev_order_date)) / 86400.0)::numeric, 2) AS avg_days_between_orders,
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY EXTRACT(EPOCH FROM (order_date - prev_order_date)) / 86400.0
    )::numeric(10, 2) AS median_days_between_orders
FROM ordered_dates
WHERE prev_order_date IS NOT NULL;

-- Q25: Customer Spend Quartiles using NTILE(4) & Percentile Distribution
WITH cust_spend AS (
    SELECT customer_id, SUM(total_amount) AS total_spend
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY customer_id
),
quartiles AS (
    SELECT customer_id, total_spend, NTILE(4) OVER (ORDER BY total_spend) AS spend_quartile
    FROM cust_spend
)
SELECT
    spend_quartile,
    COUNT(*) AS customer_count,
    MIN(total_spend) AS min_spend,
    MAX(total_spend) AS max_spend,
    ROUND(AVG(total_spend), 2) AS avg_spend
FROM quartiles
GROUP BY spend_quartile
ORDER BY spend_quartile;

-- Q26: Customer First vs Latest Order Value Comparison (FIRST_VALUE / LAST_VALUE)
SELECT DISTINCT
    customer_id,
    FIRST_VALUE(total_amount) OVER (
        PARTITION BY customer_id ORDER BY order_date ASC
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    ) AS first_order_amount,
    LAST_VALUE(total_amount) OVER (
        PARTITION BY customer_id ORDER BY order_date ASC
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    ) AS latest_order_amount
FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
ORDER BY customer_id
LIMIT 25;

-- Q27: High-Value Customers Who Ordered in Both 2025 and 2026 (INTERSECT)
SELECT customer_id FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
  AND EXTRACT(YEAR FROM order_date) = 2025
INTERSECT
SELECT customer_id FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
  AND EXTRACT(YEAR FROM order_date) = 2026
ORDER BY customer_id
LIMIT 50;

-- Q28: Customers Active in 2025 Who Have Not Ordered in 2026 (EXCEPT)
SELECT customer_id FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
  AND EXTRACT(YEAR FROM order_date) = 2025
EXCEPT
SELECT customer_id FROM retail.orders
WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
  AND EXTRACT(YEAR FROM order_date) = 2026
ORDER BY customer_id
LIMIT 50;

-- Q29: Correlated Subquery — Customers Exceeding Their Tier's Average Spend
WITH cust_totals AS (
    SELECT c.customer_id, c.customer_tier, SUM(o.total_amount) AS total_spend
    FROM retail.customers c
    JOIN retail.orders o ON o.customer_id = c.customer_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY c.customer_id, c.customer_tier
)
SELECT ct.customer_id, ct.customer_tier, ct.total_spend
FROM cust_totals ct
WHERE ct.total_spend > (
    SELECT AVG(ct2.total_spend)
    FROM cust_totals ct2
    WHERE ct2.customer_tier = ct.customer_tier
)
ORDER BY ct.total_spend DESC
LIMIT 25;

-- Q30: Customer Tier vs Review Activity Reconciliation (FULL OUTER JOIN)
WITH tier_orders AS (
    SELECT c.customer_id, c.customer_tier, COUNT(o.order_id) AS orders_cnt
    FROM retail.customers c
    JOIN retail.orders o ON o.customer_id = c.customer_id
    GROUP BY c.customer_id, c.customer_tier
),
cust_reviews AS (
    SELECT customer_id, COUNT(*) AS reviews_cnt
    FROM retail.reviews
    GROUP BY customer_id
)
SELECT
    COALESCE(to1.customer_tier, 'Unknown') AS customer_tier,
    COUNT(to1.customer_id) AS ordering_customers,
    COUNT(cr.customer_id) AS reviewing_customers,
    COALESCE(SUM(cr.reviews_cnt), 0) AS total_reviews
FROM tier_orders to1
FULL OUTER JOIN cust_reviews cr ON cr.customer_id = to1.customer_id
GROUP BY COALESCE(to1.customer_tier, 'Unknown')
ORDER BY total_reviews DESC;
