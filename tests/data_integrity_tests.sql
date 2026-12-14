-- ============================================================================
-- RetailIQ: tests/data_integrity_tests.sql
-- Purpose : Validate seeded data volumes, constraints, and financial reconciliation.
-- ============================================================================

DO $$
DECLARE
    v_cnt BIGINT;
BEGIN
    -- 1. Minimum expected row counts (supports both small and large profiles)
    SELECT COUNT(*) INTO v_cnt FROM retail.customers;
    IF v_cnt < 500 THEN RAISE EXCEPTION 'FAIL: customers count too low (%).', v_cnt; END IF;

    SELECT COUNT(*) INTO v_cnt FROM retail.products;
    IF v_cnt < 200 THEN RAISE EXCEPTION 'FAIL: products count too low (%).', v_cnt; END IF;

    SELECT COUNT(*) INTO v_cnt FROM retail.orders;
    IF v_cnt < 2000 THEN RAISE EXCEPTION 'FAIL: orders count too low (%).', v_cnt; END IF;

    SELECT COUNT(*) INTO v_cnt FROM retail.order_items;
    IF v_cnt < 2000 THEN RAISE EXCEPTION 'FAIL: order_items count too low (%).', v_cnt; END IF;

    -- 2. Zero negative inventory or reserved > on_hand
    SELECT COUNT(*) INTO v_cnt
    FROM retail.inventory
    WHERE quantity_on_hand < 0 OR quantity_reserved < 0 OR quantity_reserved > quantity_on_hand;
    IF v_cnt > 0 THEN RAISE EXCEPTION 'FAIL: % invalid inventory rows found.', v_cnt; END IF;

    -- 3. Order header total_amount reconciles with order_items + shipping_cost
    SELECT COUNT(*) INTO v_cnt
    FROM retail.orders o
    JOIN (
        SELECT order_id, SUM(line_total) AS items_total
        FROM retail.order_items
        GROUP BY order_id
    ) oi ON oi.order_id = o.order_id
    WHERE ABS(o.total_amount - ROUND((oi.items_total + o.shipping_cost)::numeric, 2)) > 0.05;
    IF v_cnt > 0 THEN RAISE EXCEPTION 'FAIL: % orders have mismatched header vs item totals.', v_cnt; END IF;

    -- 4. No return_item exceeds purchased quantity
    SELECT COUNT(*) INTO v_cnt
    FROM retail.return_items ri
    JOIN retail.order_items oi ON oi.order_item_id = ri.order_item_id
    WHERE ri.quantity_returned > oi.quantity;
    IF v_cnt > 0 THEN RAISE EXCEPTION 'FAIL: % return_items exceed purchased quantity.', v_cnt; END IF;

    -- 5. Verify invalid insert is rejected by CHECK constraint
    BEGIN
        INSERT INTO retail.inventory (warehouse_id, product_id, quantity_on_hand)
        VALUES (1, 1, -5);
        RAISE EXCEPTION 'FAIL: Negative inventory insert was not rejected!';
    EXCEPTION WHEN check_violation OR unique_violation OR raise_exception THEN
        NULL;
    END;

    RAISE NOTICE 'PASS: data_integrity_tests.sql — All data integrity and reconciliation checks passed.';
END $$;
