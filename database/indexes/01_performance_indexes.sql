-- ============================================================================
-- RetailIQ: 01_performance_indexes.sql
-- Purpose : B-tree, composite, partial, covering (INCLUDE), and GIN indexes.
-- ============================================================================

-- 1. Foreign Key & Join B-Tree Indexes
CREATE INDEX IF NOT EXISTS idx_customer_addresses_customer
    ON retail.customer_addresses (customer_id);

CREATE INDEX IF NOT EXISTS idx_products_category
    ON retail.products (category_id);

CREATE INDEX IF NOT EXISTS idx_inventory_product
    ON retail.inventory (product_id);

CREATE INDEX IF NOT EXISTS idx_inv_movements_wh_prod_date
    ON retail.inventory_movements (warehouse_id, product_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_orders_customer_date
    ON retail.orders (customer_id, order_date DESC);

CREATE INDEX IF NOT EXISTS idx_orders_warehouse
    ON retail.orders (warehouse_id);

CREATE INDEX IF NOT EXISTS idx_orders_shipping_addr
    ON retail.orders (shipping_address_id);

CREATE INDEX IF NOT EXISTS idx_order_items_product
    ON retail.order_items (product_id);

CREATE INDEX IF NOT EXISTS idx_payments_order
    ON retail.payments (order_id);

CREATE INDEX IF NOT EXISTS idx_shipments_order
    ON retail.shipments (order_id);

CREATE INDEX IF NOT EXISTS idx_returns_order
    ON retail.returns (order_id);

CREATE INDEX IF NOT EXISTS idx_returns_customer
    ON retail.returns (customer_id);

CREATE INDEX IF NOT EXISTS idx_return_items_order_item
    ON retail.return_items (order_item_id);

CREATE INDEX IF NOT EXISTS idx_reviews_product_rating
    ON retail.reviews (product_id, rating);

-- 2. Partial Indexes (narrow, high-selectivity operational queries)
CREATE INDEX IF NOT EXISTS idx_orders_valid_date_partial
    ON retail.orders (order_date)
    WHERE order_status IN ('confirmed', 'processing', 'shipped', 'delivered');

CREATE INDEX IF NOT EXISTS idx_stock_alerts_open_partial
    ON retail.stock_alerts (warehouse_id, product_id)
    WHERE alert_status = 'open';

CREATE INDEX IF NOT EXISTS idx_payments_failed_partial
    ON retail.payments (created_at)
    WHERE payment_status = 'failed';

-- 3. Covering Indexes (INCLUDE columns for Index-Only Scans)
CREATE INDEX IF NOT EXISTS idx_orders_status_date_covering
    ON retail.orders (order_status, order_date)
    INCLUDE (customer_id, total_amount, subtotal_amount, discount_amount);

CREATE INDEX IF NOT EXISTS idx_order_items_order_covering
    ON retail.order_items (order_id)
    INCLUDE (product_id, quantity, unit_price, unit_cost, discount_amount, line_total);

-- 4. GIN Indexes for Full-Text Search and JSONB
CREATE INDEX IF NOT EXISTS idx_products_search_gin
    ON retail.products USING GIN (search_vector);

CREATE INDEX IF NOT EXISTS idx_products_attributes_gin
    ON retail.products USING GIN (attributes);

CREATE INDEX IF NOT EXISTS idx_audit_logs_new_values_gin
    ON audit.audit_logs USING GIN (new_values);

CREATE INDEX IF NOT EXISTS idx_audit_logs_table_time
    ON audit.audit_logs (table_name, changed_at DESC);
