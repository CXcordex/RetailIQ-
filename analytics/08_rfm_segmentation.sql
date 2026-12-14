-- ============================================================================
-- RetailIQ: 08_rfm_segmentation.sql (Queries Q70 - Q74)
-- Purpose : RFM segmentation distribution, value share, and retention targeting.
-- ============================================================================

-- Q70: Customer RFM Segment Distribution & Revenue Contribution
SELECT
    rfm_segment,
    COUNT(*) AS customer_count,
    ROUND(COUNT(*)::numeric / SUM(COUNT(*)) OVER () * 100.0, 2) AS customer_share_pct,
    SUM(monetary) AS total_revenue,
    ROUND(SUM(monetary) / SUM(SUM(monetary)) OVER () * 100.0, 2) AS revenue_share_pct,
    ROUND(AVG(recency_days), 1) AS avg_recency_days,
    ROUND(AVG(frequency), 2) AS avg_frequency,
    ROUND(AVG(monetary), 2) AS avg_monetary
FROM analytics.mv_customer_rfm_segments
GROUP BY rfm_segment
ORDER BY total_revenue DESC;

-- Q71: Top 20 "Champions" Customers
SELECT
    customer_id,
    customer_code,
    full_name,
    recency_days,
    frequency,
    monetary,
    rfm_cell
FROM analytics.mv_customer_rfm_segments
WHERE rfm_segment = 'Champions'
ORDER BY monetary DESC, frequency DESC
LIMIT 20;

-- Q72: High-Value "At Risk" Win-Back Target List
SELECT
    r.customer_id,
    r.customer_code,
    r.full_name,
    c.email,
    r.recency_days,
    r.frequency,
    r.monetary
FROM analytics.mv_customer_rfm_segments r
JOIN retail.customers c ON c.customer_id = r.customer_id
WHERE r.rfm_segment = 'At Risk'
  AND c.is_active = TRUE
ORDER BY r.monetary DESC
LIMIT 50;

-- Q73: Cross-Tabulation of Loyalty Tier vs RFM Segment
SELECT
    c.customer_tier,
    r.rfm_segment,
    COUNT(*) AS customers_cnt,
    ROUND(AVG(r.monetary), 2) AS avg_monetary
FROM analytics.mv_customer_rfm_segments r
JOIN retail.customers c ON c.customer_id = r.customer_id
GROUP BY c.customer_tier, r.rfm_segment
ORDER BY c.customer_tier, customers_cnt DESC;

-- Q74: RFM Score (R, F, M) Average Monetary Matrix
SELECT
    r_score,
    f_score,
    COUNT(*) AS customers_cnt,
    ROUND(AVG(monetary), 2) AS avg_spend
FROM analytics.mv_customer_rfm_segments
GROUP BY r_score, f_score
ORDER BY r_score DESC, f_score DESC;
