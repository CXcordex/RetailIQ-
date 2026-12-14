-- ============================================================================
-- RetailIQ: 02_inventory_procedures.sql
-- Purpose : Procedures for inventory restocking and inter-warehouse transfers.
-- ============================================================================

-- 5. Restock inventory in a warehouse
CREATE OR REPLACE PROCEDURE retail.sp_restock_inventory(
    IN p_warehouse_id INT,
    IN p_product_id   BIGINT,
    IN p_quantity     INT,
    IN p_notes        TEXT DEFAULT 'Scheduled supplier restock'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_before INT;
BEGIN
    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Restock quantity must be positive (got %).', p_quantity;
    END IF;

    SELECT quantity_on_hand INTO v_before
    FROM retail.inventory
    WHERE warehouse_id = p_warehouse_id AND product_id = p_product_id
    FOR UPDATE;

    IF NOT FOUND THEN
        v_before := 0;
        INSERT INTO retail.inventory (
            warehouse_id, product_id, quantity_on_hand, quantity_reserved, last_restocked_at
        )
        VALUES (p_warehouse_id, p_product_id, p_quantity, 0, NOW());
    ELSE
        UPDATE retail.inventory
        SET
            quantity_on_hand  = quantity_on_hand + p_quantity,
            last_restocked_at = NOW()
        WHERE warehouse_id = p_warehouse_id AND product_id = p_product_id;
    END IF;

    INSERT INTO retail.inventory_movements (
        warehouse_id, product_id, movement_type, quantity_change,
        quantity_before, quantity_after, reference_type, notes
    )
    VALUES (
        p_warehouse_id, p_product_id, 'restock', p_quantity,
        v_before, v_before + p_quantity, 'restock', p_notes
    );
END;
$$;

-- 6. Transfer stock between two warehouses with deadlock-free lock ordering
CREATE OR REPLACE PROCEDURE retail.sp_transfer_stock(
    IN p_from_warehouse_id INT,
    IN p_to_warehouse_id   INT,
    IN p_product_id        BIGINT,
    IN p_quantity          INT,
    IN p_notes             TEXT DEFAULT 'Inter-warehouse rebalance'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_first_wh    INT;
    v_second_wh   INT;
    v_from_avail  INT;
    v_from_oh     INT;
    v_to_oh       INT;
BEGIN
    IF p_from_warehouse_id = p_to_warehouse_id THEN
        RAISE EXCEPTION 'Source and destination warehouses must differ.';
    END IF;

    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Transfer quantity must be positive.';
    END IF;

    -- Lock in ascending warehouse_id order to prevent deadlocks
    v_first_wh  := LEAST(p_from_warehouse_id, p_to_warehouse_id);
    v_second_wh := GREATEST(p_from_warehouse_id, p_to_warehouse_id);

    PERFORM 1 FROM retail.inventory
    WHERE warehouse_id = v_first_wh AND product_id = p_product_id
    FOR UPDATE;

    PERFORM 1 FROM retail.inventory
    WHERE warehouse_id = v_second_wh AND product_id = p_product_id
    FOR UPDATE;

    SELECT (quantity_on_hand - quantity_reserved), quantity_on_hand
    INTO v_from_avail, v_from_oh
    FROM retail.inventory
    WHERE warehouse_id = p_from_warehouse_id AND product_id = p_product_id;

    IF NOT FOUND OR v_from_avail < p_quantity THEN
        RAISE EXCEPTION 'Insufficient available stock in source warehouse % (available: %, requested: %).',
            p_from_warehouse_id, COALESCE(v_from_avail, 0), p_quantity;
    END IF;

    UPDATE retail.inventory
    SET quantity_on_hand = quantity_on_hand - p_quantity
    WHERE warehouse_id = p_from_warehouse_id AND product_id = p_product_id;

    INSERT INTO retail.inventory_movements (
        warehouse_id, product_id, movement_type, quantity_change,
        quantity_before, quantity_after, reference_type, reference_id, notes
    )
    VALUES (
        p_from_warehouse_id, p_product_id, 'transfer_out', -p_quantity,
        v_from_oh, v_from_oh - p_quantity, 'warehouse', p_to_warehouse_id, p_notes
    );

    SELECT quantity_on_hand INTO v_to_oh
    FROM retail.inventory
    WHERE warehouse_id = p_to_warehouse_id AND product_id = p_product_id;

    IF NOT FOUND THEN
        v_to_oh := 0;
        INSERT INTO retail.inventory (
            warehouse_id, product_id, quantity_on_hand, quantity_reserved, last_restocked_at
        )
        VALUES (p_to_warehouse_id, p_product_id, p_quantity, 0, NOW());
    ELSE
        UPDATE retail.inventory
        SET quantity_on_hand = quantity_on_hand + p_quantity,
            last_restocked_at = NOW()
        WHERE warehouse_id = p_to_warehouse_id AND product_id = p_product_id;
    END IF;

    INSERT INTO retail.inventory_movements (
        warehouse_id, product_id, movement_type, quantity_change,
        quantity_before, quantity_after, reference_type, reference_id, notes
    )
    VALUES (
        p_to_warehouse_id, p_product_id, 'transfer_in', p_quantity,
        v_to_oh, v_to_oh + p_quantity, 'warehouse', p_from_warehouse_id, p_notes
    );
END;
$$;
