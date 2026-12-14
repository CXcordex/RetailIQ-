-- ============================================================================
-- RetailIQ: 01_roles_and_privileges.sql
-- Purpose : Create least-privilege database roles and grant schema/table/
--           column/routine permissions. Passwords are supplied via psql vars.
-- ============================================================================

\if :{?admin_pw}
\else
\set admin_pw 'change_me_admin_pw'
\set analyst_pw 'change_me_analyst_pw'
\set inventory_pw 'change_me_inventory_pw'
\set finance_pw 'change_me_finance_pw'
\set readonly_pw 'change_me_readonly_pw'
\endif

SELECT set_config('retailiq.admin_pw', :'admin_pw', false);
SELECT set_config('retailiq.analyst_pw', :'analyst_pw', false);
SELECT set_config('retailiq.inventory_pw', :'inventory_pw', false);
SELECT set_config('retailiq.finance_pw', :'finance_pw', false);
SELECT set_config('retailiq.readonly_pw', :'readonly_pw', false);

-- 1. Create Roles (idempotent)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'retail_admin') THEN
        EXECUTE format('CREATE ROLE retail_admin LOGIN PASSWORD %L', current_setting('retailiq.admin_pw'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'retail_analyst') THEN
        EXECUTE format('CREATE ROLE retail_analyst LOGIN PASSWORD %L', current_setting('retailiq.analyst_pw'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'inventory_manager') THEN
        EXECUTE format('CREATE ROLE inventory_manager LOGIN PASSWORD %L', current_setting('retailiq.inventory_pw'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'finance_manager') THEN
        EXECUTE format('CREATE ROLE finance_manager LOGIN PASSWORD %L', current_setting('retailiq.finance_pw'));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'retail_readonly') THEN
        EXECUTE format('CREATE ROLE retail_readonly LOGIN PASSWORD %L', current_setting('retailiq.readonly_pw'));
    END IF;
END $$;

-- 2. Revoke default PUBLIC privileges
REVOKE ALL ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON SCHEMA retail, analytics, security, audit FROM PUBLIC;

-- 3. retail_admin: full operational & analytical control (non-superuser)
GRANT USAGE, CREATE ON SCHEMA retail, analytics, security, audit TO retail_admin;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA retail, analytics, security, audit TO retail_admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA retail, analytics, security, audit TO retail_admin;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA retail, analytics, security, audit TO retail_admin;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA retail, analytics, security, audit TO retail_admin;

-- 4. retail_analyst: analytics + masked customer views (no raw PII or raw payments)
GRANT USAGE ON SCHEMA analytics, security TO retail_analyst;
GRANT SELECT ON ALL TABLES IN SCHEMA analytics TO retail_analyst;
GRANT EXECUTE ON FUNCTION analytics.get_monthly_revenue(INT, INT) TO retail_analyst;
GRANT USAGE ON SCHEMA retail TO retail_analyst;
GRANT SELECT ON retail.categories, retail.products, retail.warehouses, retail.orders, retail.order_items,
                retail.shipments, retail.returns, retail.return_items, retail.reviews, retail.discounts TO retail_analyst;
GRANT SELECT (customer_id, customer_code, customer_tier, is_active, created_at) ON retail.customers TO retail_analyst;

-- 5. inventory_manager: inventory, warehouses, products, suppliers, alerts
GRANT USAGE ON SCHEMA retail, analytics TO inventory_manager;
GRANT SELECT ON retail.categories, retail.products, retail.suppliers, retail.warehouses, retail.orders, retail.order_items, retail.customer_addresses TO inventory_manager;
GRANT SELECT, INSERT, UPDATE ON retail.inventory, retail.inventory_movements, retail.stock_alerts, retail.product_suppliers TO inventory_manager;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA retail TO inventory_manager;
GRANT SELECT ON analytics.warehouse_stock_summary, analytics.mv_warehouse_stock_summary, analytics.supplier_performance TO inventory_manager;
GRANT EXECUTE ON FUNCTION retail.get_available_stock(INT, BIGINT) TO inventory_manager;
GRANT EXECUTE ON FUNCTION retail.calculate_reorder_quantity(INT, BIGINT, INT) TO inventory_manager;
GRANT EXECUTE ON PROCEDURE retail.sp_restock_inventory(INT, BIGINT, INT, TEXT) TO inventory_manager;
GRANT EXECUTE ON PROCEDURE retail.sp_transfer_stock(INT, INT, BIGINT, INT, TEXT) TO inventory_manager;

-- 6. finance_manager: payments, orders, returns, audit logs, financial analytics
GRANT USAGE ON SCHEMA retail, analytics, audit TO finance_manager;
GRANT SELECT ON retail.orders, retail.order_items, retail.customers, retail.customer_addresses, retail.discounts TO finance_manager;
GRANT SELECT, INSERT, UPDATE ON retail.payments, retail.returns, retail.return_items TO finance_manager;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA retail TO finance_manager;
GRANT SELECT ON ALL TABLES IN SCHEMA analytics TO finance_manager;
GRANT SELECT ON audit.audit_logs TO finance_manager;
GRANT EXECUTE ON PROCEDURE retail.sp_process_payment(BIGINT, VARCHAR, VARCHAR, NUMERIC) TO finance_manager;
GRANT EXECUTE ON PROCEDURE retail.sp_process_return(BIGINT, BIGINT, INT, VARCHAR, VARCHAR) TO finance_manager;

-- 7. retail_readonly: strictly read-only on analytics & masked security views
GRANT USAGE ON SCHEMA analytics, security TO retail_readonly;
GRANT SELECT ON ALL TABLES IN SCHEMA analytics TO retail_readonly;
