-- ============================================================================
-- RetailIQ: 03_audit_validation_triggers.sql
-- Purpose : Audit logging (JSONB) for orders, product prices, and payments,
--           plus order status transition & return item validation triggers.
-- ============================================================================

-- 1. Validate order status transitions
CREATE OR REPLACE FUNCTION retail.fn_validate_order_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.order_status = NEW.order_status THEN
        RETURN NEW;
    END IF;

    IF OLD.order_status IN ('cancelled', 'refunded') THEN
        RAISE EXCEPTION 'Order % in terminal status "%" cannot transition to "%".',
            OLD.order_id, OLD.order_status, NEW.order_status;
    END IF;

    IF OLD.order_status = 'delivered' AND NEW.order_status NOT IN ('refunded') THEN
        RAISE EXCEPTION 'Delivered order % can only transition to "refunded", not "%".',
            OLD.order_id, NEW.order_status;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_validate_transition ON retail.orders;
CREATE TRIGGER trg_orders_validate_transition
BEFORE UPDATE OF order_status ON retail.orders
FOR EACH ROW
EXECUTE FUNCTION retail.fn_validate_order_transition();

-- 2. Audit order status & financial changes
CREATE OR REPLACE FUNCTION audit.fn_audit_orders()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit.audit_logs (schema_name, table_name, record_id, action, new_values)
        VALUES ('retail', 'orders', NEW.order_id::text, 'INSERT',
                jsonb_build_object('order_number', NEW.order_number, 'order_status', NEW.order_status, 'total_amount', NEW.total_amount));
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.order_status IS DISTINCT FROM NEW.order_status OR OLD.total_amount IS DISTINCT FROM NEW.total_amount THEN
            INSERT INTO audit.audit_logs (schema_name, table_name, record_id, action, old_values, new_values)
            VALUES ('retail', 'orders', NEW.order_id::text, 'UPDATE',
                    jsonb_build_object('order_status', OLD.order_status, 'total_amount', OLD.total_amount),
                    jsonb_build_object('order_status', NEW.order_status, 'total_amount', NEW.total_amount));
        END IF;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO audit.audit_logs (schema_name, table_name, record_id, action, old_values)
        VALUES ('retail', 'orders', OLD.order_id::text, 'DELETE',
                jsonb_build_object('order_number', OLD.order_number, 'order_status', OLD.order_status, 'total_amount', OLD.total_amount));
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_audit ON retail.orders;
CREATE TRIGGER trg_orders_audit
AFTER INSERT OR UPDATE OR DELETE ON retail.orders
FOR EACH ROW
EXECUTE FUNCTION audit.fn_audit_orders();

-- 3. Audit product price and cost changes
CREATE OR REPLACE FUNCTION audit.fn_audit_product_price()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    IF OLD.unit_price IS DISTINCT FROM NEW.unit_price OR OLD.unit_cost IS DISTINCT FROM NEW.unit_cost THEN
        INSERT INTO audit.audit_logs (schema_name, table_name, record_id, action, old_values, new_values)
        VALUES ('retail', 'products', NEW.product_id::text, 'UPDATE',
                jsonb_build_object('sku', OLD.sku, 'unit_cost', OLD.unit_cost, 'unit_price', OLD.unit_price),
                jsonb_build_object('sku', NEW.sku, 'unit_cost', NEW.unit_cost, 'unit_price', NEW.unit_price));
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_products_price_audit ON retail.products;
CREATE TRIGGER trg_products_price_audit
AFTER UPDATE OF unit_price, unit_cost ON retail.products
FOR EACH ROW
EXECUTE FUNCTION audit.fn_audit_product_price();

-- 4. Audit payment inserts and status/amount changes
CREATE OR REPLACE FUNCTION audit.fn_audit_payments()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit.audit_logs (schema_name, table_name, record_id, action, new_values)
        VALUES ('retail', 'payments', NEW.payment_id::text, 'INSERT',
                jsonb_build_object('order_id', NEW.order_id, 'payment_status', NEW.payment_status, 'amount', NEW.amount, 'method', NEW.payment_method));
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.payment_status IS DISTINCT FROM NEW.payment_status OR OLD.amount IS DISTINCT FROM NEW.amount THEN
            INSERT INTO audit.audit_logs (schema_name, table_name, record_id, action, old_values, new_values)
            VALUES ('retail', 'payments', NEW.payment_id::text, 'UPDATE',
                    jsonb_build_object('payment_status', OLD.payment_status, 'amount', OLD.amount),
                    jsonb_build_object('payment_status', NEW.payment_status, 'amount', NEW.amount));
        END IF;
        RETURN NEW;
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_payments_audit ON retail.payments;
CREATE TRIGGER trg_payments_audit
AFTER INSERT OR UPDATE ON retail.payments
FOR EACH ROW
EXECUTE FUNCTION audit.fn_audit_payments();

-- 5. Return item validation (enforces quantity & refund caps even on direct SQL inserts)
CREATE OR REPLACE FUNCTION retail.fn_validate_return_item()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_purchased_qty    INT;
    v_line_total       NUMERIC(12, 2);
    v_other_returned   INT;
BEGIN
    SELECT quantity, line_total
    INTO v_purchased_qty, v_line_total
    FROM retail.order_items
    WHERE order_item_id = NEW.order_item_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order item % not found.', NEW.order_item_id;
    END IF;

    SELECT COALESCE(SUM(ri.quantity_returned), 0)
    INTO v_other_returned
    FROM retail.return_items ri
    JOIN retail.returns r ON r.return_id = ri.return_id
    WHERE ri.order_item_id = NEW.order_item_id
      AND ri.return_item_id IS DISTINCT FROM NEW.return_item_id
      AND r.return_status <> 'rejected';

    IF (v_other_returned + NEW.quantity_returned) > v_purchased_qty THEN
        RAISE EXCEPTION 'Total returned quantity (%) exceeds purchased quantity (%) for order_item %.',
            (v_other_returned + NEW.quantity_returned), v_purchased_qty, NEW.order_item_id;
    END IF;

    IF NEW.refund_amount > v_line_total THEN
        RAISE EXCEPTION 'Return item refund (%) exceeds original line_total (%).',
            NEW.refund_amount, v_line_total;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_return_items_validate ON retail.return_items;
CREATE TRIGGER trg_return_items_validate
BEFORE INSERT OR UPDATE ON retail.return_items
FOR EACH ROW
EXECUTE FUNCTION retail.fn_validate_return_item();
