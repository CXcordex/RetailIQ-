-- ============================================================================
-- RetailIQ: 01_materialized_views.sql
-- Purpose : Materialized views for expensive analytical aggregations, with
--           UNIQUE indexes to support REFRESH MATERIALIZED VIEW CONCURRENTLY.
-- ============================================================================

-- 1. Monthly Revenue Summary MV
CREATE MATERIALIZED VIEW IF NOT EXISTS analytics.mv_monthly_revenue_summary AS
SELECT * FROM analytics.monthly_revenue_summary
WITH DATA;

CREATE UNIQUE INDEX IF NOT EXISTS uq_mv_monthly_rev_month
    ON analytics.mv_monthly_revenue_summary (revenue_month);

-- 2. Product Performance MV
CREATE MATERIALIZED VIEW IF NOT EXISTS analytics.mv_product_performance AS
SELECT * FROM analytics.product_performance
WITH DATA;

CREATE UNIQUE INDEX IF NOT EXISTS uq_mv_product_perf_id
    ON analytics.mv_product_performance (product_id);

-- 3. Customer RFM Segments MV
CREATE MATERIALIZED VIEW IF NOT EXISTS analytics.mv_customer_rfm_segments AS
SELECT * FROM analytics.customer_rfm_segments
WITH DATA;

CREATE UNIQUE INDEX IF NOT EXISTS uq_mv_customer_rfm_id
    ON analytics.mv_customer_rfm_segments (customer_id);

-- 4. Warehouse Stock Summary MV
CREATE MATERIALIZED VIEW IF NOT EXISTS analytics.mv_warehouse_stock_summary AS
SELECT * FROM analytics.warehouse_stock_summary
WITH DATA;

CREATE UNIQUE INDEX IF NOT EXISTS uq_mv_warehouse_stock_id
    ON analytics.mv_warehouse_stock_summary (warehouse_id);
