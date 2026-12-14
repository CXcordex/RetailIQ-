-- ============================================================================
-- RetailIQ: 05_payment_analytics.sql (Queries Q51 - Q57)
-- Purpose : Payment success/failure rates, method revenue, and anomaly detection.
-- ============================================================================

-- Q51: Overall Payment Success & Failure Rates
SELECT
    COUNT(*) AS total_payment_attempts,
    COUNT(*) FILTER (WHERE payment_status = 'completed') AS completed_payments,
    COUNT(*) FILTER (WHERE payment_status = 'failed') AS failed_payments,
    COUNT(*) FILTER (WHERE payment_status IN ('refunded', 'partially_refunded')) AS refunded_payments,
    ROUND(COUNT(*) FILTER (WHERE payment_status = 'completed')::numeric / NULLIF(COUNT(*), 0) * 100.0, 2) AS success_rate_pct,
    ROUND(COUNT(*) FILTER (WHERE payment_status = 'failed')::numeric / NULLIF(COUNT(*), 0) * 100.0, 2) AS failure_rate_pct
FROM retail.payments;

-- Q52: Revenue and Ticket Size by Payment Method
SELECT
    payment_method,
    COUNT(*) FILTER (WHERE payment_status = 'completed') AS successful_txns,
    SUM(amount) FILTER (WHERE payment_status = 'completed') AS total_volume,
    ROUND(AVG(amount) FILTER (WHERE payment_status = 'completed'), 2) AS avg_ticket,
    ROUND(
        SUM(amount) FILTER (WHERE payment_status = 'completed')
        / NULLIF(SUM(SUM(amount) FILTER (WHERE payment_status = 'completed')) OVER (), 0) * 100.0, 2
    ) AS volume_share_pct
FROM retail.payments
GROUP BY payment_method
ORDER BY total_volume DESC;

-- Q53: Top Payment Failure Reasons
SELECT
    COALESCE(failure_reason, 'Unspecified') AS failure_reason,
    COUNT(*) AS failure_count,
    SUM(amount) AS failed_volume
FROM retail.payments
WHERE payment_status = 'failed'
GROUP BY COALESCE(failure_reason, 'Unspecified')
ORDER BY failure_count DESC;

-- Q54: Duplicate Payment / Multiple-Attempt Order Indicators
SELECT
    p.order_id,
    o.order_number,
    COUNT(*) AS payment_rows,
    COUNT(*) FILTER (WHERE p.payment_status = 'completed') AS completed_rows,
    SUM(p.amount) FILTER (WHERE p.payment_status = 'completed') AS total_charged,
    o.total_amount AS order_total
FROM retail.payments p
JOIN retail.orders o ON o.order_id = p.order_id
GROUP BY p.order_id, o.order_number, o.total_amount
HAVING COUNT(*) > 1
ORDER BY completed_rows DESC, payment_rows DESC
LIMIT 25;

-- Q55: Unusually Large Transaction Indicators (> Mean + 3 * StdDev)
WITH stats AS (
    SELECT
        AVG(amount) AS mean_amt,
        STDDEV_POP(amount) AS std_amt
    FROM retail.payments
    WHERE payment_status = 'completed'
)
SELECT
    p.payment_id,
    p.order_id,
    o.customer_id,
    p.payment_method,
    p.amount,
    ROUND(s.mean_amt, 2) AS avg_payment,
    ROUND((p.amount - s.mean_amt) / NULLIF(s.std_amt, 0), 2) AS z_score
FROM retail.payments p
JOIN retail.orders o ON o.order_id = p.order_id
CROSS JOIN stats s
WHERE p.payment_status = 'completed'
  AND p.amount > (s.mean_amt + 3 * s.std_amt)
ORDER BY p.amount DESC
LIMIT 25;

-- Q56: Rule-Based Suspicious Transaction Detection (High Value + Rapid Retries)
WITH order_attempts AS (
    SELECT
        p.order_id,
        o.customer_id,
        COUNT(*) AS attempt_count,
        COUNT(*) FILTER (WHERE p.payment_status = 'failed') AS failed_attempts,
        MAX(p.amount) AS max_amount
    FROM retail.payments p
    JOIN retail.orders o ON o.order_id = p.order_id
    GROUP BY p.order_id, o.customer_id
)
SELECT
    oa.order_id,
    oa.customer_id,
    oa.attempt_count,
    oa.failed_attempts,
    oa.max_amount,
    CASE
        WHEN oa.failed_attempts >= 2 AND oa.max_amount > 1000 THEN 'HIGH_RISK'
        WHEN oa.failed_attempts >= 1 AND oa.max_amount > 1500 THEN 'MEDIUM_RISK'
        ELSE 'LOW_RISK'
    END AS risk_flag
FROM order_attempts oa
WHERE oa.failed_attempts >= 1
ORDER BY oa.max_amount DESC
LIMIT 30;

-- Q57: Monthly Payment Success Rate Trend
SELECT
    DATE_TRUNC('month', created_at)::date AS pay_month,
    COUNT(*) AS total_attempts,
    COUNT(*) FILTER (WHERE payment_status = 'completed') AS completed,
    ROUND(COUNT(*) FILTER (WHERE payment_status = 'completed')::numeric / NULLIF(COUNT(*), 0) * 100.0, 2) AS success_rate_pct
FROM retail.payments
GROUP BY DATE_TRUNC('month', created_at)::date
ORDER BY pay_month;
