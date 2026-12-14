-- ============================================================================
-- RetailIQ: 01_updated_at_triggers.sql
-- Purpose : Automatic updated_at timestamp maintenance across operational tables.
-- ============================================================================

CREATE OR REPLACE FUNCTION retail.fn_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := NOW();
    RETURN NEW;
END;
$$;

DO $$
DECLARE
    v_tbl TEXT;
    v_tables TEXT[] := ARRAY[
        'customers', 'customer_addresses', 'categories', 'products',
        'suppliers', 'product_suppliers', 'warehouses', 'inventory',
        'orders', 'payments', 'shipments', 'returns', 'reviews', 'discounts'
    ];
BEGIN
    FOREACH v_tbl IN ARRAY v_tables LOOP
        EXECUTE format(
            'DROP TRIGGER IF EXISTS trg_%I_updated_at ON retail.%I;
             CREATE TRIGGER trg_%I_updated_at
             BEFORE UPDATE ON retail.%I
             FOR EACH ROW
             EXECUTE FUNCTION retail.fn_set_updated_at();',
            v_tbl, v_tbl, v_tbl, v_tbl
        );
    END LOOP;
END $$;
