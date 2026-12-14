-- ============================================================================
-- RetailIQ: 02_inventory_triggers.sql
-- Purpose : Prevent invalid stock updates, auto-generate/resolve stock_alerts,
--           and log ad-hoc manual inventory adjustments.
-- ============================================================================

-- 1. Guard against invalid stock quantities
CREATE OR REPLACE FUNCTION retail.fn_validate_inventory_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.quantity_on_hand < 0 THEN
        RAISE EXCEPTION 'Invalid inventory update: quantity_on_hand (%) cannot be negative for product % in warehouse %.',
            NEW.quantity_on_hand, NEW.product_id, NEW.warehouse_id;
    END IF;

    IF NEW.quantity_reserved < 0 THEN
        RAISE EXCEPTION 'Invalid inventory update: quantity_reserved (%) cannot be negative.',
            NEW.quantity_reserved;
    END IF;

    IF NEW.quantity_reserved > NEW.quantity_on_hand THEN
        RAISE EXCEPTION 'Invalid inventory update: quantity_reserved (%) cannot exceed quantity_on_hand (%).',
            NEW.quantity_reserved, NEW.quantity_on_hand;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_inventory_validate ON retail.inventory;
CREATE TRIGGER trg_inventory_validate
BEFORE INSERT OR UPDATE ON retail.inventory
FOR EACH ROW
EXECUTE FUNCTION retail.fn_validate_inventory_update();

-- 2. Low-stock / out-of-stock alert automation
CREATE OR REPLACE FUNCTION retail.fn_manage_stock_alerts()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_avail      INT := NEW.quantity_on_hand - NEW.quantity_reserved;
    v_alert_type VARCHAR(25);
BEGIN
    IF v_avail <= NEW.reorder_level THEN
        v_alert_type := CASE WHEN v_avail = 0 THEN 'out_of_stock' ELSE 'low_stock' END;

        -- Update existing open alert or insert a new one
        UPDATE retail.stock_alerts
        SET
            alert_type        = v_alert_type,
            current_available = v_avail
        WHERE warehouse_id = NEW.warehouse_id
          AND product_id = NEW.product_id
          AND alert_status = 'open';

        IF NOT FOUND THEN
            INSERT INTO retail.stock_alerts (
                warehouse_id, product_id, alert_type, current_available, reorder_level, alert_status
            )
            VALUES (
                NEW.warehouse_id, NEW.product_id, v_alert_type, v_avail, NEW.reorder_level, 'open'
            );
        END IF;
    ELSE
        -- Auto-resolve open alerts when stock rises above reorder_level
        UPDATE retail.stock_alerts
        SET
            alert_status      = 'resolved',
            current_available = v_avail,
            resolved_at       = NOW()
        WHERE warehouse_id = NEW.warehouse_id
          AND product_id = NEW.product_id
          AND alert_status = 'open';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_inventory_stock_alerts ON retail.inventory;
CREATE TRIGGER trg_inventory_stock_alerts
AFTER INSERT OR UPDATE OF quantity_on_hand, quantity_reserved, reorder_level ON retail.inventory
FOR EACH ROW
EXECUTE FUNCTION retail.fn_manage_stock_alerts();
