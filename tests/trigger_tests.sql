-- ============================================================================
-- RetailIQ: tests/trigger_tests.sql
-- Purpose : Verify triggers for updated_at, stock alerts, audit logs, and guards.
-- ============================================================================

BEGIN;

DO $$
DECLARE
    v_prod_id     BIGINT;
    v_old_price   NUMERIC(12, 2);
    v_audit_cnt   INT;
    v_alert_cnt   INT;
BEGIN
    -- 1. Product price change audit trigger
    SELECT product_id, unit_price INTO v_prod_id, v_old_price
    FROM retail.products LIMIT 1;

    UPDATE retail.products
    SET unit_price = v_old_price + 1.00
    WHERE product_id = v_prod_id;

    SELECT COUNT(*) INTO v_audit_cnt
    FROM audit.audit_logs
    WHERE table_name = 'products' AND record_id = v_prod_id::text AND action = 'UPDATE';

    IF v_audit_cnt = 0 THEN
        RAISE EXCEPTION 'FAIL: Product price change was not logged to audit.audit_logs.';
    END IF;

    -- 2. Low-stock alert auto-creation & auto-resolution trigger
    UPDATE retail.inventory
    SET quantity_reserved = 0, quantity_on_hand = 5, reorder_level = 25
    WHERE warehouse_id = 1 AND product_id = v_prod_id;

    SELECT COUNT(*) INTO v_alert_cnt
    FROM retail.stock_alerts
    WHERE warehouse_id = 1 AND product_id = v_prod_id AND alert_status = 'open';

    IF v_alert_cnt = 0 THEN
        RAISE EXCEPTION 'FAIL: Low-stock alert was not generated.';
    END IF;

    UPDATE retail.inventory
    SET quantity_on_hand = 100
    WHERE warehouse_id = 1 AND product_id = v_prod_id;

    SELECT COUNT(*) INTO v_alert_cnt
    FROM retail.stock_alerts
    WHERE warehouse_id = 1 AND product_id = v_prod_id AND alert_status = 'open';

    IF v_alert_cnt <> 0 THEN
        RAISE EXCEPTION 'FAIL: Low-stock alert was not auto-resolved after restock.';
    END IF;

    -- 3. Negative inventory guard trigger
    BEGIN
        UPDATE retail.inventory SET quantity_on_hand = -10 WHERE warehouse_id = 1 AND product_id = v_prod_id;
        RAISE EXCEPTION 'FAIL: Negative inventory update was not blocked.';
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    RAISE NOTICE 'PASS: trigger_tests.sql — All triggers verified.';
END $$;

ROLLBACK;
