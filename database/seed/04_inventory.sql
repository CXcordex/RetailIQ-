-- ============================================================================
-- RetailIQ: 04_inventory.sql
-- Purpose : Seed inventory across all 10 warehouses and initial restock movements.
-- ============================================================================

\if :{?seed_val}
\else
\set seed_val 0.42
\endif

SELECT setseed(:seed_val);

DO $$
DECLARE
    v_existing INT;
BEGIN
    SELECT COUNT(*) INTO v_existing FROM retail.inventory;
    IF v_existing > 0 THEN
        RAISE NOTICE 'Inventory already seeded (% rows). Skipping.', v_existing;
        RETURN;
    END IF;

    -- Populate inventory for every (warehouse, product) pair with realistic stock distribution:
    -- ~4% out-of-stock, ~10% low-stock, ~86% healthy stock
    INSERT INTO retail.inventory (
        warehouse_id, product_id, quantity_on_hand, quantity_reserved,
        reorder_level, reorder_quantity, last_restocked_at
    )
    SELECT
        w.warehouse_id,
        p.product_id,
        CASE
            WHEN ((w.warehouse_id * 31 + p.product_id) % 25) = 0 THEN 0
            WHEN ((w.warehouse_id * 31 + p.product_id) % 10) = 0 THEN 5 + ((p.product_id * w.warehouse_id) % 15)
            ELSE 60 + ((p.product_id * 13 + w.warehouse_id * 7) % 350)
        END AS qty_on_hand,
        0 AS qty_reserved,
        25 AS reorder_level,
        120 AS reorder_quantity,
        NOW() - ((1 + (p.product_id % 45)) * INTERVAL '1 day')
    FROM retail.warehouses w
    CROSS JOIN retail.products p
    ON CONFLICT (warehouse_id, product_id) DO NOTHING;

    -- Log initial restock movements
    INSERT INTO retail.inventory_movements (
        warehouse_id, product_id, movement_type, quantity_change,
        quantity_before, quantity_after, reference_type, notes, created_at
    )
    SELECT
        i.warehouse_id,
        i.product_id,
        'restock',
        i.quantity_on_hand,
        0,
        i.quantity_on_hand,
        'initial_seed',
        'Initial warehouse stock allocation',
        COALESCE(i.last_restocked_at, NOW())
    FROM retail.inventory i
    WHERE i.quantity_on_hand > 0;

    RAISE NOTICE 'Seeded inventory and initial stock movements.';
END $$;
