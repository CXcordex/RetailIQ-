-- ============================================================================
-- RetailIQ: 01_order_payment_procedures.sql
-- Purpose : Transactional procedures for order creation, payment processing,
--           order cancellation, and returns/refunds with row-level locking.
-- Inventory Ownership Rule:
--   * sp_create_order   : Reserves stock (increments quantity_reserved).
--   * sp_process_payment: Finalizes sale (decrements quantity_on_hand & quantity_reserved).
--   * sp_cancel_order   : Releases reservation (if pending) or restocks (if confirmed/processing).
--   * sp_process_return : Restocks returned good-condition items (increments quantity_on_hand).
-- ============================================================================

-- 1. Create an order atomically with deadlock-free inventory locking
CREATE OR REPLACE PROCEDURE retail.sp_create_order(
    IN  p_customer_id         BIGINT,
    IN  p_warehouse_id        INT,
    IN  p_shipping_address_id BIGINT,
    IN  p_items               JSONB,
    IN  p_discount_code       VARCHAR,
    IN  p_shipping_cost       NUMERIC(10, 2),
    OUT p_order_id            BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_item          JSONB;
    v_product_id    BIGINT;
    v_qty           INT;
    v_avail         INT;
    v_on_hand       INT;
    v_unit_price    NUMERIC(12, 2);
    v_unit_cost     NUMERIC(12, 2);
    v_tax_rate      NUMERIC(5, 4);
    v_disc_price    NUMERIC(12, 2);
    v_line_disc     NUMERIC(12, 2);
    v_line_tax      NUMERIC(12, 2);
    v_line_total    NUMERIC(12, 2);
    v_subtotal      NUMERIC(12, 2) := 0.00;
    v_total_disc    NUMERIC(12, 2) := 0.00;
    v_total_tax     NUMERIC(12, 2) := 0.00;
    v_order_number  VARCHAR(30);
BEGIN
    IF p_items IS NULL OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Order must contain at least one item.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM retail.customers WHERE customer_id = p_customer_id AND is_active = TRUE) THEN
        RAISE EXCEPTION 'Active customer % not found.', p_customer_id;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM retail.warehouses WHERE warehouse_id = p_warehouse_id AND is_active = TRUE) THEN
        RAISE EXCEPTION 'Active warehouse % not found.', p_warehouse_id;
    END IF;

    v_order_number := 'ORD-' || TO_CHAR(NOW(), 'YYYYMMDDHH24MISS') || '-' || LPAD((FLOOR(random() * 9999))::text, 4, '0');

    INSERT INTO retail.orders (
        order_number, customer_id, shipping_address_id, warehouse_id,
        order_status, shipping_cost
    )
    VALUES (
        v_order_number, p_customer_id, p_shipping_address_id, p_warehouse_id,
        'pending', COALESCE(p_shipping_cost, 0.00)
    )
    RETURNING order_id INTO p_order_id;

    -- Process items in deterministic product_id order to prevent deadlocks
    FOR v_item IN
        SELECT value
        FROM jsonb_array_elements(p_items) AS t(value)
        ORDER BY (value->>'product_id')::bigint
    LOOP
        v_product_id := (v_item->>'product_id')::bigint;
        v_qty        := (v_item->>'quantity')::int;

        IF v_qty IS NULL OR v_qty <= 0 THEN
            RAISE EXCEPTION 'Invalid quantity % for product %.', v_qty, v_product_id;
        END IF;

        -- Lock inventory row for update
        SELECT (quantity_on_hand - quantity_reserved), quantity_on_hand
        INTO v_avail, v_on_hand
        FROM retail.inventory
        WHERE warehouse_id = p_warehouse_id
          AND product_id = v_product_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Product % is not stocked in warehouse %.', v_product_id, p_warehouse_id;
        END IF;

        IF v_avail < v_qty THEN
            RAISE EXCEPTION 'Insufficient stock for product % in warehouse %: available %, requested %.',
                v_product_id, p_warehouse_id, v_avail, v_qty;
        END IF;

        SELECT unit_price, unit_cost, tax_rate
        INTO v_unit_price, v_unit_cost, v_tax_rate
        FROM retail.products
        WHERE product_id = v_product_id AND is_active = TRUE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Active product % not found.', v_product_id;
        END IF;

        v_disc_price := retail.calculate_discounted_price(v_product_id, p_discount_code);
        v_line_disc  := ROUND(((v_unit_price - v_disc_price) * v_qty)::numeric, 2);
        v_line_tax   := ROUND(((v_disc_price * v_qty) * v_tax_rate)::numeric, 2);
        v_line_total := ROUND(((v_disc_price * v_qty) + v_line_tax)::numeric, 2);

        INSERT INTO retail.order_items (
            order_id, product_id, quantity, unit_price, unit_cost,
            discount_amount, tax_amount, line_total
        )
        VALUES (
            p_order_id, v_product_id, v_qty, v_unit_price, v_unit_cost,
            v_line_disc, v_line_tax, v_line_total
        );

        -- Reserve stock
        UPDATE retail.inventory
        SET quantity_reserved = quantity_reserved + v_qty
        WHERE warehouse_id = p_warehouse_id AND product_id = v_product_id;

        INSERT INTO retail.inventory_movements (
            warehouse_id, product_id, movement_type, quantity_change,
            quantity_before, quantity_after, reference_type, reference_id, notes
        )
        VALUES (
            p_warehouse_id, v_product_id, 'reservation', -v_qty,
            v_avail, v_avail - v_qty, 'order', p_order_id,
            'Stock reserved for order ' || v_order_number
        );

        v_subtotal   := v_subtotal + (v_unit_price * v_qty);
        v_total_disc := v_total_disc + v_line_disc;
        v_total_tax  := v_total_tax + v_line_tax;
    END LOOP;

    UPDATE retail.orders
    SET
        subtotal_amount = ROUND(v_subtotal, 2),
        discount_amount = ROUND(v_total_disc, 2),
        tax_amount      = ROUND(v_total_tax, 2),
        total_amount    = ROUND((v_subtotal - v_total_disc + v_total_tax + COALESCE(p_shipping_cost, 0.00))::numeric, 2)
    WHERE order_id = p_order_id;
END;
$$;

-- 2. Process payment idempotently and finalize inventory deduction
CREATE OR REPLACE PROCEDURE retail.sp_process_payment(
    IN  p_order_id        BIGINT,
    IN  p_idempotency_key VARCHAR(100),
    IN  p_payment_method  VARCHAR(30),
    IN  p_amount          NUMERIC(12, 2),
    OUT p_payment_id      BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_status  VARCHAR(20);
    v_order_total   NUMERIC(12, 2);
    v_warehouse_id  INT;
    v_item          RECORD;
    v_before_oh     INT;
BEGIN
    -- Idempotency check: return existing payment if key already processed
    SELECT payment_id INTO p_payment_id
    FROM retail.payments
    WHERE idempotency_key = p_idempotency_key;

    IF FOUND THEN
        RAISE NOTICE 'Idempotent replay detected for key %. Returning payment_id %.', p_idempotency_key, p_payment_id;
        RETURN;
    END IF;

    SELECT order_status, total_amount, warehouse_id
    INTO v_order_status, v_order_total, v_warehouse_id
    FROM retail.orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % not found.', p_order_id;
    END IF;

    IF v_order_status <> 'pending' THEN
        RAISE EXCEPTION 'Order % cannot be paid in status "%".', p_order_id, v_order_status;
    END IF;

    IF p_amount <> v_order_total THEN
        RAISE EXCEPTION 'Payment amount % does not match order total %.', p_amount, v_order_total;
    END IF;

    INSERT INTO retail.payments (
        order_id, idempotency_key, payment_method, payment_status,
        amount, transaction_ref, paid_at
    )
    VALUES (
        p_order_id, p_idempotency_key, p_payment_method, 'completed',
        p_amount, 'TXN-' || p_order_id || '-' || EXTRACT(EPOCH FROM NOW())::bigint, NOW()
    )
    RETURNING payment_id INTO p_payment_id;

    UPDATE retail.orders
    SET order_status = 'confirmed'
    WHERE order_id = p_order_id;

    -- Convert reservation into actual physical deduction
    FOR v_item IN
        SELECT product_id, quantity
        FROM retail.order_items
        WHERE order_id = p_order_id
        ORDER BY product_id
    LOOP
        SELECT quantity_on_hand INTO v_before_oh
        FROM retail.inventory
        WHERE warehouse_id = v_warehouse_id AND product_id = v_item.product_id
        FOR UPDATE;

        UPDATE retail.inventory
        SET
            quantity_on_hand  = quantity_on_hand - v_item.quantity,
            quantity_reserved = GREATEST(quantity_reserved - v_item.quantity, 0)
        WHERE warehouse_id = v_warehouse_id AND product_id = v_item.product_id;

        INSERT INTO retail.inventory_movements (
            warehouse_id, product_id, movement_type, quantity_change,
            quantity_before, quantity_after, reference_type, reference_id, notes
        )
        VALUES (
            v_warehouse_id, v_item.product_id, 'sale', -v_item.quantity,
            v_before_oh, v_before_oh - v_item.quantity, 'order', p_order_id,
            'Stock deducted upon payment confirmation'
        );
    END LOOP;
END;
$$;

-- 3. Cancel an order and release or restock inventory
CREATE OR REPLACE PROCEDURE retail.sp_cancel_order(
    IN p_order_id BIGINT,
    IN p_reason   TEXT DEFAULT 'Customer requested cancellation'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status       VARCHAR(20);
    v_warehouse_id INT;
    v_item         RECORD;
    v_before_oh    INT;
    v_before_res   INT;
BEGIN
    SELECT order_status, warehouse_id
    INTO v_status, v_warehouse_id
    FROM retail.orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % not found.', p_order_id;
    END IF;

    IF v_status NOT IN ('pending', 'confirmed', 'processing') THEN
        RAISE EXCEPTION 'Order % cannot be cancelled in status "%".', p_order_id, v_status;
    END IF;

    FOR v_item IN
        SELECT product_id, quantity
        FROM retail.order_items
        WHERE order_id = p_order_id
        ORDER BY product_id
    LOOP
        SELECT quantity_on_hand, quantity_reserved
        INTO v_before_oh, v_before_res
        FROM retail.inventory
        WHERE warehouse_id = v_warehouse_id AND product_id = v_item.product_id
        FOR UPDATE;

        IF v_status = 'pending' THEN
            UPDATE retail.inventory
            SET quantity_reserved = GREATEST(quantity_reserved - v_item.quantity, 0)
            WHERE warehouse_id = v_warehouse_id AND product_id = v_item.product_id;

            INSERT INTO retail.inventory_movements (
                warehouse_id, product_id, movement_type, quantity_change,
                quantity_before, quantity_after, reference_type, reference_id, notes
            )
            VALUES (
                v_warehouse_id, v_item.product_id, 'release', v_item.quantity,
                (v_before_oh - v_before_res), (v_before_oh - GREATEST(v_before_res - v_item.quantity, 0)),
                'order', p_order_id, p_reason
            );
        ELSE
            UPDATE retail.inventory
            SET quantity_on_hand = quantity_on_hand + v_item.quantity
            WHERE warehouse_id = v_warehouse_id AND product_id = v_item.product_id;

            INSERT INTO retail.inventory_movements (
                warehouse_id, product_id, movement_type, quantity_change,
                quantity_before, quantity_after, reference_type, reference_id, notes
            )
            VALUES (
                v_warehouse_id, v_item.product_id, 'restock', v_item.quantity,
                v_before_oh, v_before_oh + v_item.quantity,
                'order', p_order_id, 'Order cancellation restock: ' || p_reason
            );
        END IF;
    END LOOP;

    UPDATE retail.payments
    SET payment_status = 'refunded'
    WHERE order_id = p_order_id AND payment_status = 'completed';

    UPDATE retail.orders
    SET order_status = 'cancelled',
        notes = COALESCE(notes || ' | ', '') || p_reason
    WHERE order_id = p_order_id;
END;
$$;

-- 4. Process a product return and refund with strict quantity and refund caps
CREATE OR REPLACE PROCEDURE retail.sp_process_return(
    IN  p_order_id          BIGINT,
    IN  p_order_item_id     BIGINT,
    IN  p_quantity_returned INT,
    IN  p_return_reason     VARCHAR(100),
    IN  p_condition_status  VARCHAR(30),
    OUT p_return_id         BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_customer_id       BIGINT;
    v_warehouse_id      INT;
    v_order_status      VARCHAR(20);
    v_item_order_id     BIGINT;
    v_product_id        BIGINT;
    v_purchased_qty     INT;
    v_line_total        NUMERIC(12, 2);
    v_already_returned  INT;
    v_refund_amt        NUMERIC(12, 2);
    v_paid_total        NUMERIC(12, 2);
    v_already_refunded  NUMERIC(12, 2);
    v_before_oh         INT;
    v_restock           BOOLEAN := (p_condition_status IN ('unopened', 'opened_good'));
BEGIN
    IF p_quantity_returned <= 0 THEN
        RAISE EXCEPTION 'Return quantity must be positive.';
    END IF;

    SELECT customer_id, warehouse_id, order_status
    INTO v_customer_id, v_warehouse_id, v_order_status
    FROM retail.orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND OR v_order_status NOT IN ('delivered', 'refunded') THEN
        RAISE EXCEPTION 'Order % is not eligible for return (status: %).', p_order_id, COALESCE(v_order_status, 'missing');
    END IF;

    SELECT order_id, product_id, quantity, line_total
    INTO v_item_order_id, v_product_id, v_purchased_qty, v_line_total
    FROM retail.order_items
    WHERE order_item_id = p_order_item_id;

    IF NOT FOUND OR v_item_order_id <> p_order_id THEN
        RAISE EXCEPTION 'Order item % does not belong to order %.', p_order_item_id, p_order_id;
    END IF;

    SELECT COALESCE(SUM(ri.quantity_returned), 0)
    INTO v_already_returned
    FROM retail.return_items ri
    JOIN retail.returns r ON r.return_id = ri.return_id
    WHERE ri.order_item_id = p_order_item_id
      AND r.return_status <> 'rejected';

    IF (v_already_returned + p_quantity_returned) > v_purchased_qty THEN
        RAISE EXCEPTION 'Return quantity % exceeds remaining returnable quantity % (purchased: %, returned: %).',
            p_quantity_returned, (v_purchased_qty - v_already_returned), v_purchased_qty, v_already_returned;
    END IF;

    v_refund_amt := ROUND(((v_line_total / v_purchased_qty) * p_quantity_returned)::numeric, 2);

    SELECT COALESCE(SUM(amount), 0.00) INTO v_paid_total
    FROM retail.payments
    WHERE order_id = p_order_id AND payment_status IN ('completed', 'partially_refunded', 'refunded');

    SELECT COALESCE(SUM(refund_amount), 0.00) INTO v_already_refunded
    FROM retail.returns
    WHERE order_id = p_order_id AND return_status = 'refunded';

    IF (v_already_refunded + v_refund_amt) > v_paid_total THEN
        RAISE EXCEPTION 'Refund % would exceed total paid amount % (already refunded: %).',
            v_refund_amt, v_paid_total, v_already_refunded;
    END IF;

    INSERT INTO retail.returns (
        order_id, customer_id, return_status, return_reason, refund_amount, processed_at
    )
    VALUES (
        p_order_id, v_customer_id, 'refunded', p_return_reason, v_refund_amt, NOW()
    )
    RETURNING return_id INTO p_return_id;

    INSERT INTO retail.return_items (
        return_id, order_item_id, quantity_returned, refund_amount, condition_status, restocked
    )
    VALUES (
        p_return_id, p_order_item_id, p_quantity_returned, v_refund_amt, p_condition_status, v_restock
    );

    IF v_restock THEN
        SELECT quantity_on_hand INTO v_before_oh
        FROM retail.inventory
        WHERE warehouse_id = v_warehouse_id AND product_id = v_product_id
        FOR UPDATE;

        UPDATE retail.inventory
        SET quantity_on_hand = quantity_on_hand + p_quantity_returned
        WHERE warehouse_id = v_warehouse_id AND product_id = v_product_id;

        INSERT INTO retail.inventory_movements (
            warehouse_id, product_id, movement_type, quantity_change,
            quantity_before, quantity_after, reference_type, reference_id, notes
        )
        VALUES (
            v_warehouse_id, v_product_id, 'return_restock', p_quantity_returned,
            v_before_oh, v_before_oh + p_quantity_returned, 'return', p_return_id,
            'Restocked from customer return'
        );
    END IF;
END;
$$;
