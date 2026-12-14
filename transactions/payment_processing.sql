-- ============================================================================
-- RetailIQ: transactions/payment_processing.sql
-- Purpose : Demonstrate idempotent payment processing (preventing duplicate charges).
-- ============================================================================

BEGIN;

DO $$
DECLARE
    v_cust_id   BIGINT;
    v_wh_id     INT;
    v_prod_id   BIGINT;
    v_order_id  BIGINT;
    v_total     NUMERIC(12, 2);
    v_pay_1     BIGINT;
    v_pay_2     BIGINT;
    v_idemp_key TEXT := 'IDEMP-DEMO-REPLAY-001';
BEGIN
    SELECT customer_id INTO v_cust_id FROM retail.customers WHERE is_active = TRUE LIMIT 1;
    SELECT warehouse_id INTO v_wh_id  FROM retail.warehouses WHERE is_active = TRUE LIMIT 1;
    SELECT product_id INTO v_prod_id  FROM retail.inventory
    WHERE warehouse_id = v_wh_id AND (quantity_on_hand - quantity_reserved) >= 5 LIMIT 1;

    CALL retail.sp_create_order(
        v_cust_id, v_wh_id, NULL,
        jsonb_build_array(jsonb_build_object('product_id', v_prod_id, 'quantity', 1)),
        NULL, 0.00, v_order_id
    );

    SELECT total_amount INTO v_total FROM retail.orders WHERE order_id = v_order_id;

    -- First payment attempt
    CALL retail.sp_process_payment(v_order_id, v_idemp_key, 'upi', v_total, v_pay_1);
    -- Duplicate retry with the exact same idempotency_key
    CALL retail.sp_process_payment(v_order_id, v_idemp_key, 'upi', v_total, v_pay_2);

    IF v_pay_1 = v_pay_2 THEN
        RAISE NOTICE 'Idempotency verified: both calls returned payment_id % without duplicate charge.', v_pay_1;
    ELSE
        RAISE EXCEPTION 'Idempotency failed: % <> %', v_pay_1, v_pay_2;
    END IF;
END $$;

ROLLBACK;
