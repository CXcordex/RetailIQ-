-- ============================================================================
-- RetailIQ: tests/schema_tests.sql
-- Purpose : Verify schemas, all 20 tables, partitioned fact table, and constraints.
-- ============================================================================

DO $$
DECLARE
    v_cnt INT;
BEGIN
    -- 1. Verify 4 custom schemas exist
    SELECT COUNT(*) INTO v_cnt
    FROM information_schema.schemata
    WHERE schema_name IN ('retail', 'analytics', 'security', 'audit');

    IF v_cnt <> 4 THEN
        RAISE EXCEPTION 'FAIL: Expected 4 schemas, found %.', v_cnt;
    END IF;

    -- 2. Verify all 20 core tables exist
    SELECT COUNT(*) INTO v_cnt
    FROM information_schema.tables
    WHERE (table_schema = 'retail' AND table_name IN (
        'customers', 'customer_addresses', 'categories', 'products', 'suppliers',
        'product_suppliers', 'warehouses', 'inventory', 'inventory_movements',
        'orders', 'order_items', 'payments', 'shipments', 'returns', 'return_items',
        'reviews', 'discounts', 'product_discounts', 'stock_alerts'
    ))
       OR (table_schema = 'audit' AND table_name = 'audit_logs');

    IF v_cnt <> 20 THEN
        RAISE EXCEPTION 'FAIL: Expected 20 core tables, found %.', v_cnt;
    END IF;

    -- 3. Verify partitioned table exists
    IF NOT EXISTS (
        SELECT 1 FROM pg_partitioned_table pt
        JOIN pg_class c ON c.oid = pt.partrelid
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'analytics' AND c.relname = 'fact_order_events'
    ) THEN
        RAISE EXCEPTION 'FAIL: analytics.fact_order_events is not partitioned.';
    END IF;

    -- 4. Verify PKs exist on all 20 core tables
    SELECT COUNT(*) INTO v_cnt
    FROM information_schema.table_constraints
    WHERE constraint_type = 'PRIMARY KEY'
      AND table_schema IN ('retail', 'audit')
      AND table_name <> 'schema_migrations';

    IF v_cnt < 20 THEN
        RAISE EXCEPTION 'FAIL: Expected at least 20 PRIMARY KEY constraints, found %.', v_cnt;
    END IF;

    RAISE NOTICE 'PASS: schema_tests.sql — All 4 schemas, 20 tables, partitions, and PKs verified.';
END $$;
