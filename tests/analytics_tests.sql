-- ============================================================================
-- RetailIQ: tests/analytics_tests.sql
-- Purpose : Verify executive dashboard KPIs, MV consistency, and revenue math.
-- ============================================================================

DO $$
DECLARE
    v_exec         RECORD;
    v_live_rev     NUMERIC(14, 2);
    v_mv_rev       NUMERIC(14, 2);
    v_live_wh_cnt  INT;
    v_mv_wh_cnt    INT;
BEGIN
    -- 1. Executive dashboard returns non-null core metrics
    SELECT * INTO v_exec FROM analytics.v_executive_dashboard;
    IF v_exec.total_revenue IS NULL OR v_exec.total_orders <= 0 THEN
        RAISE EXCEPTION 'FAIL: Executive dashboard returned invalid totals.';
    END IF;

    -- 2. Materialized view matches live view for monthly revenue
    SELECT COALESCE(SUM(gross_revenue), 0) INTO v_live_rev FROM analytics.monthly_revenue_summary;
    SELECT COALESCE(SUM(gross_revenue), 0) INTO v_mv_rev   FROM analytics.mv_monthly_revenue_summary;

    IF ABS(v_live_rev - v_mv_rev) > 0.01 THEN
        RAISE EXCEPTION 'FAIL: mv_monthly_revenue_summary (%) out of sync with live view (%).', v_mv_rev, v_live_rev;
    END IF;

    -- 3. Warehouse stock MV row count matches live view
    SELECT COUNT(*) INTO v_live_wh_cnt FROM analytics.warehouse_stock_summary;
    SELECT COUNT(*) INTO v_mv_wh_cnt   FROM analytics.mv_warehouse_stock_summary;
    IF v_live_wh_cnt <> v_mv_wh_cnt THEN
        RAISE EXCEPTION 'FAIL: Warehouse MV row count mismatch (% vs %).', v_mv_wh_cnt, v_live_wh_cnt;
    END IF;

    RAISE NOTICE 'PASS: analytics_tests.sql — Executive KPIs and MV consistency verified (total_revenue=%).', v_exec.total_revenue;
END $$;
