-- ============================================================================
-- RetailIQ: 07_cohort_analysis.sql (Queries Q65 - Q69)
-- Purpose : Monthly acquisition cohorts, retention matrix, and cohort LTV.
-- ============================================================================

-- Q65: Monthly Customer Acquisition Cohort Size
WITH cohorts AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', MIN(order_date))::date AS cohort_month
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY customer_id
)
SELECT
    cohort_month,
    COUNT(*) AS new_customers_acquired
FROM cohorts
GROUP BY cohort_month
ORDER BY cohort_month;

-- Q66: Monthly Cohort Retention Matrix (Months 0 to 6)
WITH first_orders AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', MIN(order_date))::date AS cohort_month
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY customer_id
),
activity AS (
    SELECT DISTINCT
        fo.customer_id,
        fo.cohort_month,
        (EXTRACT(YEAR FROM age(DATE_TRUNC('month', o.order_date), fo.cohort_month)) * 12
         + EXTRACT(MONTH FROM age(DATE_TRUNC('month', o.order_date), fo.cohort_month)))::int AS month_offset
    FROM first_orders fo
    JOIN retail.orders o ON o.customer_id = fo.customer_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
),
cohort_sizes AS (
    SELECT cohort_month, COUNT(*) AS cohort_size
    FROM first_orders
    GROUP BY cohort_month
)
SELECT
    cs.cohort_month,
    cs.cohort_size,
    ROUND(COUNT(*) FILTER (WHERE a.month_offset = 1)::numeric / cs.cohort_size * 100.0, 2) AS m1_pct,
    ROUND(COUNT(*) FILTER (WHERE a.month_offset = 2)::numeric / cs.cohort_size * 100.0, 2) AS m2_pct,
    ROUND(COUNT(*) FILTER (WHERE a.month_offset = 3)::numeric / cs.cohort_size * 100.0, 2) AS m3_pct,
    ROUND(COUNT(*) FILTER (WHERE a.month_offset = 4)::numeric / cs.cohort_size * 100.0, 2) AS m4_pct,
    ROUND(COUNT(*) FILTER (WHERE a.month_offset = 5)::numeric / cs.cohort_size * 100.0, 2) AS m5_pct,
    ROUND(COUNT(*) FILTER (WHERE a.month_offset = 6)::numeric / cs.cohort_size * 100.0, 2) AS m6_pct
FROM cohort_sizes cs
LEFT JOIN activity a ON a.cohort_month = cs.cohort_month
GROUP BY cs.cohort_month, cs.cohort_size
ORDER BY cs.cohort_month;

-- Q67: Cohort Cumulative Revenue & Average LTV per Acquired Customer
WITH first_orders AS (
    SELECT customer_id, DATE_TRUNC('month', MIN(order_date))::date AS cohort_month
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY customer_id
)
SELECT
    fo.cohort_month,
    COUNT(DISTINCT fo.customer_id) AS cohort_customers,
    COUNT(o.order_id) AS total_orders,
    SUM(o.total_amount) AS cohort_revenue,
    ROUND(SUM(o.total_amount) / COUNT(DISTINCT fo.customer_id), 2) AS avg_ltv_per_customer
FROM first_orders fo
JOIN retail.orders o ON o.customer_id = fo.customer_id
WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
GROUP BY fo.cohort_month
ORDER BY fo.cohort_month;

-- Q68: Time-to-Second-Purchase Distribution by Cohort
WITH ranked_orders AS (
    SELECT
        customer_id,
        order_date,
        ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_date) AS ord_seq
    FROM retail.orders
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
),
first_second AS (
    SELECT
        r1.customer_id,
        DATE_TRUNC('month', r1.order_date)::date AS cohort_month,
        EXTRACT(EPOCH FROM (r2.order_date - r1.order_date)) / 86400.0 AS days_to_second
    FROM ranked_orders r1
    JOIN ranked_orders r2 ON r2.customer_id = r1.customer_id AND r2.ord_seq = 2
    WHERE r1.ord_seq = 1
)
SELECT
    cohort_month,
    COUNT(*) AS converted_to_second_order,
    ROUND(AVG(days_to_second)::numeric, 1) AS avg_days_to_second_order
FROM first_second
GROUP BY cohort_month
ORDER BY cohort_month;

-- Q69: Overall 30-Day Retention Rate Using Stored Function
SELECT
    DATE_TRUNC('month', d)::date AS cohort_month,
    retail.calculate_customer_retention(DATE_TRUNC('month', d)::date) AS next_month_retention_pct
FROM generate_series(
    DATE_TRUNC('month', NOW() - INTERVAL '12 months'),
    DATE_TRUNC('month', NOW() - INTERVAL '2 months'),
    INTERVAL '1 month'
) AS d
ORDER BY cohort_month;
