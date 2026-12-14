-- ============================================================================
-- RetailIQ: transactions/rollback_demo.sql
-- Purpose : Demonstrate SAVEPOINT and ROLLBACK on insufficient stock / error.
-- ============================================================================

BEGIN;

-- Step 1: Create a valid savepoint before attempting a risky operation
SAVEPOINT before_over_order;

DO $$
DECLARE
    v_cust_id  BIGINT;
    v_wh_id    INT;
    v_prod_id  BIGINT;
    v_order_id BIGINT;
BEGIN
    SELECT customer_id INTO v_cust_id FROM retail.customers WHERE is_active = TRUE LIMIT 1;
    SELECT warehouse_id INTO v_wh_id  FROM retail.warehouses WHERE is_active = TRUE LIMIT 1;
    SELECT product_id INTO v_prod_id  FROM retail.inventory WHERE warehouse_id = v_wh_id LIMIT 1;

    -- Attempt to order 999,999 units (exceeds warehouse stock)
    BEGIN
        CALL retail.sp_create_order(
            v_cust_id, v_wh_id, NULL,
            jsonb_build_array(jsonb_build_object('product_id', v_prod_id, 'quantity', 999999)),
            NULL, 0.00, v_order_id
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'Expected rollback triggered: %', SQLERRM;
    END;
END $$;

ROLLBACK TO SAVEPOINT before_over_order;

-- Outer transaction remains healthy and can proceed or roll back cleanly
SELECT 'Savepoint recovery succeeded' AS status;

ROLLBACK;
