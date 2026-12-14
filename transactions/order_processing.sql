-- ============================================================================
-- RetailIQ: transactions/order_processing.sql
-- Purpose : Demonstrate atomic order creation and payment confirmation using ACID.
-- ============================================================================

BEGIN;

DO $$
DECLARE
    v_cust_id   BIGINT;
    v_addr_id   BIGINT;
    v_wh_id     INT;
    v_prod1     BIGINT;
    v_prod2     BIGINT;
    v_order_id  BIGINT;
    v_total     NUMERIC(12, 2);
    v_pay_id    BIGINT;
BEGIN
    SELECT customer_id INTO v_cust_id FROM retail.customers WHERE is_active = TRUE ORDER BY customer_id LIMIT 1;
    SELECT address_id  INTO v_addr_id FROM retail.customer_addresses WHERE customer_id = v_cust_id LIMIT 1;
    SELECT warehouse_id INTO v_wh_id  FROM retail.warehouses WHERE is_active = TRUE ORDER BY warehouse_id LIMIT 1;

    -- Pick two in-stock products in that warehouse
    SELECT i.product_id INTO v_prod1
    FROM retail.inventory i
    WHERE i.warehouse_id = v_wh_id AND (i.quantity_on_hand - i.quantity_reserved) >= 5
    ORDER BY i.product_id LIMIT 1;

    SELECT i.product_id INTO v_prod2
    FROM retail.inventory i
    WHERE i.warehouse_id = v_wh_id AND (i.quantity_on_hand - i.quantity_reserved) >= 5 AND i.product_id <> v_prod1
    ORDER BY i.product_id LIMIT 1;

    CALL retail.sp_create_order(
        p_customer_id         => v_cust_id,
        p_warehouse_id        => v_wh_id,
        p_shipping_address_id => v_addr_id,
        p_items               => jsonb_build_array(
            jsonb_build_object('product_id', v_prod1, 'quantity', 2),
            jsonb_build_object('product_id', v_prod2, 'quantity', 1)
        ),
        p_discount_code       => NULL,
        p_shipping_cost       => 9.99,
        p_order_id            => v_order_id
    );

    SELECT total_amount INTO v_total FROM retail.orders WHERE order_id = v_order_id;

    CALL retail.sp_process_payment(
        p_order_id        => v_order_id,
        p_idempotency_key => 'DEMO-TX-' || v_order_id || '-' || EXTRACT(EPOCH FROM NOW())::bigint,
        p_payment_method  => 'credit_card',
        p_amount          => v_total,
        p_payment_id      => v_pay_id
    );

    RAISE NOTICE 'Order % created and paid (payment_id=%, total=%).', v_order_id, v_pay_id, v_total;
END $$;

-- Rollback at end of demo so sample run leaves dataset clean (replace with COMMIT for persistence)
ROLLBACK;
