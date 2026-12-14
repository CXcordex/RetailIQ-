-- ============================================================================
-- RetailIQ: 09_executive_dashboard.sql (Queries Q75 - Q78)
-- Purpose : Executive KPI reporting, regional/category cube, and risk monitor.
-- ============================================================================

-- Q75: Executive KPI Dashboard Snapshot (Single-Row Summary)
SELECT * FROM analytics.v_executive_dashboard;

-- Q76: Executive Monthly Trendline (Last 12 Months)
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
LIMIT 12;

-- Q77: Top 5 Categories by Gross Profit and Return Rate
SELECT
    category_name,
    SUM(units_sold) AS total_units_sold,
    SUM(gross_revenue) AS total_revenue,
    SUM(gross_profit) AS total_gross_profit,
    ROUND(SUM(units_returned)::numeric / NULLIF(SUM(units_sold), 0) * 100.0, 2) AS return_rate_pct
FROM analytics.mv_product_performance
GROUP BY category_name
ORDER BY total_gross_profit DESC
LIMIT 5;

-- Q78: Operational Risk Summary (Stockouts, Open Alerts, Delayed Shipments)
SELECT
    (SELECT COUNT(*) FROM retail.stock_alerts WHERE alert_status = 'open' AND alert_type = 'out_of_stock') AS open_stockouts,
    (SELECT COUNT(*) FROM retail.stock_alerts WHERE alert_status = 'open' AND alert_type = 'low_stock') AS open_low_stock,
    (SELECT COUNT(*) FROM retail.shipments WHERE shipment_status = 'delayed') AS currently_delayed_shipments,
    (SELECT COUNT(*) FROM retail.returns WHERE return_status = 'requested') AS pending_returns;
