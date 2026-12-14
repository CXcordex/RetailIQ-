-- ============================================================================
-- RetailIQ: reports/executive_summary.sql
-- Purpose : Executive SQL reporting script for pgAdmin / psql / CSV export.
-- ============================================================================

\echo '=== 1. EXECUTIVE KPI SNAPSHOT ==='
SELECT * FROM analytics.v_executive_dashboard;

\echo '=== 2. LAST 6 MONTHS REVENUE & MARGIN ==='
SELECT
    revenue_month,
    total_orders,
    active_customers,
    gross_revenue,
    gross_profit,
    gross_margin_pct,
    avg_order_value
FROM analytics.mv_monthly_revenue_summary
ORDER BY revenue_month DESC
LIMIT 6;

\echo '=== 3. RFM SEGMENTATION SUMMARY ==='
SELECT
    rfm_segment,
    COUNT(*) AS customers,
    SUM(monetary) AS segment_revenue,
    ROUND(AVG(monetary), 2) AS avg_ltv
FROM analytics.mv_customer_rfm_segments
GROUP BY rfm_segment
ORDER BY segment_revenue DESC;

\echo '=== 4. WAREHOUSE INVENTORY HEALTH ==='
SELECT * FROM analytics.mv_warehouse_stock_summary
ORDER BY inventory_cost_value DESC;
