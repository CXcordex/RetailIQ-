-- ============================================================================
-- RetailIQ: tests/function_tests.sql
-- Purpose : Unit tests for all 10 stored functions including error handling.
-- ============================================================================

DO $$
DECLARE
    v_cust_id   BIGINT;
    v_prod_id   BIGINT;
    v_order_id  BIGINT;
    v_clv       NUMERIC(14, 2);
    v_seg       TEXT;
    v_margin    NUMERIC(6, 2);
    v_avail     INT;
    v_disc_px   NUMERIC(12, 2);
    v_ord_tot   NUMERIC(14, 2);
    v_turnover  NUMERIC(10, 4);
    v_reorder   INT;
    v_m_rev     NUMERIC(14, 2);
    v_ret_pct   NUMERIC(6, 2);
BEGIN
    SELECT customer_id INTO v_cust_id FROM retail.orders WHERE order_status = 'delivered' LIMIT 1;
    SELECT product_id  INTO v_prod_id FROM retail.products WHERE is_active = TRUE LIMIT 1;
    SELECT order_id    INTO v_order_id FROM retail.orders WHERE order_status = 'delivered' LIMIT 1;

    v_clv := retail.calculate_customer_lifetime_value(v_cust_id);
    IF v_clv < 0 THEN RAISE EXCEPTION 'FAIL: Negative CLV (%).', v_clv; END IF;

    v_seg := retail.get_customer_segment(v_cust_id);
    IF v_seg IS NULL THEN RAISE EXCEPTION 'FAIL: NULL customer segment.'; END IF;

    v_margin := retail.calculate_product_profit_margin(v_prod_id);
    IF v_margin IS NULL THEN RAISE EXCEPTION 'FAIL: NULL profit margin.'; END IF;

    v_avail := retail.get_available_stock(1, v_prod_id);
    IF v_avail < 0 THEN RAISE EXCEPTION 'FAIL: Negative available stock (%).', v_avail; END IF;

    v_disc_px := retail.calculate_discounted_price(v_prod_id, NULL);
    IF v_disc_px <= 0 THEN RAISE EXCEPTION 'FAIL: Invalid discounted price (%).', v_disc_px; END IF;

    v_ord_tot := retail.calculate_order_total(v_order_id);
    IF v_ord_tot <= 0 THEN RAISE EXCEPTION 'FAIL: Invalid order total (%).', v_ord_tot; END IF;

    v_turnover := retail.calculate_inventory_turnover(v_prod_id, 365);
    IF v_turnover < 0 THEN RAISE EXCEPTION 'FAIL: Negative turnover (%).', v_turnover; END IF;

    v_reorder := retail.calculate_reorder_quantity(1, v_prod_id, 7);
    IF v_reorder < 0 THEN RAISE EXCEPTION 'FAIL: Negative reorder qty (%).', v_reorder; END IF;

    v_m_rev := analytics.get_monthly_revenue(EXTRACT(YEAR FROM NOW())::int, EXTRACT(MONTH FROM NOW())::int);
    IF v_m_rev < 0 THEN RAISE EXCEPTION 'FAIL: Negative monthly revenue (%).', v_m_rev; END IF;

    v_ret_pct := retail.calculate_customer_retention((NOW() - INTERVAL '3 months')::date);
    IF v_ret_pct < 0 OR v_ret_pct > 100 THEN RAISE EXCEPTION 'FAIL: Invalid retention pct (%).', v_ret_pct; END IF;

    -- Verify exception handling for non-existent customer
    BEGIN
        PERFORM retail.calculate_customer_lifetime_value(-999999);
        RAISE EXCEPTION 'FAIL: Non-existent customer did not raise exception.';
    EXCEPTION WHEN no_data_found THEN
        NULL;
    END;

    RAISE NOTICE 'PASS: function_tests.sql — All 10 stored functions verified.';
END $$;
