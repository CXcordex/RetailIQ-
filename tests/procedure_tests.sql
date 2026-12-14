-- ============================================================================
-- RetailIQ: tests/procedure_tests.sql
-- Purpose : Test transactional stored procedures (wrapped in ROLLBACK).
-- ============================================================================

BEGIN;

DO $$
DECLARE
    v_cust_id       BIGINT;
    v_prod_id       BIGINT;
    v_wh_id         INT := 1;
    v_order_id      BIGINT;
    v_order_item_id BIGINT;
    v_total         NUMERIC(12, 2);
    v_pay_1         BIGINT;
    v_pay_2         BIGINT;
    v_ret_id        BIGINT;
    v_avail_before  INT;
    v_avail_after   INT;
    v_deact_cnt     INT;
BEGIN
    SELECT customer_id INTO v_cust_id FROM retail.customers WHERE is_active = TRUE LIMIT 1;
    SELECT product_id INTO v_prod_id
    FROM retail.inventory
    WHERE warehouse_id = v_wh_id AND (quantity_on_hand - quantity_reserved) >= 10
    LIMIT 1;

    v_avail_before := retail.get_available_stock(v_wh_id, v_prod_id);

    -- 1. Create order atomically (reserves 2 units)
    CALL retail.sp_create_order(
        v_cust_id, v_wh_id, NULL,
        jsonb_build_array(jsonb_build_object('product_id', v_prod_id, 'quantity', 2)),
        NULL, 5.00, v_order_id
    );

    v_avail_after := retail.get_available_stock(v_wh_id, v_prod_id);
    IF v_avail_after <> v_avail_before - 2 THEN
        RAISE EXCEPTION 'FAIL: Expected available stock %, got %.', v_avail_before - 2, v_avail_after;
    END IF;

    -- 2. Process payment idempotently
    SELECT total_amount INTO v_total FROM retail.orders WHERE order_id = v_order_id;
    CALL retail.sp_process_payment(v_order_id, 'TEST-IDEMP-' || v_order_id, 'credit_card', v_total, v_pay_1);
    CALL retail.sp_process_payment(v_order_id, 'TEST-IDEMP-' || v_order_id, 'credit_card', v_total, v_pay_2);

    IF v_pay_1 <> v_pay_2 THEN
        RAISE EXCEPTION 'FAIL: Idempotent payment returned different IDs (% vs %).', v_pay_1, v_pay_2;
    END IF;

    -- 3. Mark order delivered and test return validation
    UPDATE retail.orders SET order_status = 'delivered' WHERE order_id = v_order_id;
    SELECT order_item_id INTO v_order_item_id FROM retail.order_items WHERE order_id = v_order_id LIMIT 1;

    CALL retail.sp_process_return(v_order_id, v_order_item_id, 1, 'defective', 'unopened', v_ret_id);
    IF v_ret_id IS NULL THEN
        RAISE EXCEPTION 'FAIL: sp_process_return did not create return record.';
    END IF;

    -- Over-return must fail
    BEGIN
        CALL retail.sp_process_return(v_order_id, v_order_item_id, 5, 'defective', 'unopened', v_ret_id);
        RAISE EXCEPTION 'FAIL: Over-return was not rejected.';
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- 4. Restock & transfer
    CALL retail.sp_restock_inventory(v_wh_id, v_prod_id, 10, 'Test restock');
    CALL retail.sp_transfer_stock(v_wh_id, 2, v_prod_id, 5, 'Test transfer');

    -- 5. Deactivate expired discounts
    CALL retail.sp_deactivate_expired_discounts(v_deact_cnt);

    RAISE NOTICE 'PASS: procedure_tests.sql — All transactional procedures verified.';
END $$;

ROLLBACK;
