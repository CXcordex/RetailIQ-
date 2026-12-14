-- ============================================================================
-- RetailIQ: 03_maintenance_procedures.sql
-- Purpose : Procedures for discount lifecycle and materialized view refreshes.
-- ============================================================================

-- 7. Deactivate expired promotional discounts
CREATE OR REPLACE PROCEDURE retail.sp_deactivate_expired_discounts(
    OUT p_deactivated_count INT
)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE retail.discounts
    SET is_active = FALSE
    WHERE is_active = TRUE
      AND ends_at < NOW();

    GET DIAGNOSTICS p_deactivated_count = ROW_COUNT;
    RAISE NOTICE 'Deactivated % expired discount(s).', p_deactivated_count;
END;
$$;

-- 8. Refresh all analytical materialized views
-- Note: CONCURRENTLY requires a UNIQUE index on the materialized view and cannot
-- run inside an explicit transaction block when called via REFRESH MATERIALIZED VIEW CONCURRENTLY.
-- When called via CALL inside a procedure, PostgreSQL executes non-concurrently inside the procedure's
-- atomic context; for concurrent refresh without blocking readers, run REFRESH MATERIALIZED VIEW CONCURRENTLY
-- directly from psql/cron outside a transaction block.
CREATE OR REPLACE PROCEDURE analytics.sp_refresh_materialized_views()
LANGUAGE plpgsql
AS $$
BEGIN
    REFRESH MATERIALIZED VIEW analytics.mv_monthly_revenue_summary;
    REFRESH MATERIALIZED VIEW analytics.mv_product_performance;
    REFRESH MATERIALIZED VIEW analytics.mv_customer_rfm_segments;
    REFRESH MATERIALIZED VIEW analytics.mv_warehouse_stock_summary;
    RAISE NOTICE 'All analytical materialized views refreshed successfully.';
END;
$$;
