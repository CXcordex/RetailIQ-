-- ============================================================================
-- RetailIQ: 03_constraints.sql
-- Purpose : Apply UNIQUE, CHECK, and FOREIGN KEY constraints with explicit
--           ON DELETE and ON UPDATE referential integrity rules.
-- ============================================================================

-- 1. retail.customers
ALTER TABLE retail.customers
    ADD CONSTRAINT uq_customers_code UNIQUE (customer_code),
    ADD CONSTRAINT uq_customers_email UNIQUE (email),
    ADD CONSTRAINT chk_customers_tier CHECK (customer_tier IN ('standard', 'silver', 'gold', 'platinum'));

-- 2. retail.customer_addresses
ALTER TABLE retail.customer_addresses
    ADD CONSTRAINT fk_addresses_customer
        FOREIGN KEY (customer_id) REFERENCES retail.customers(customer_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT chk_addresses_type CHECK (address_type IN ('billing', 'shipping')),
    ADD CONSTRAINT chk_addresses_region CHECK (region IN ('Northeast', 'Southeast', 'Midwest', 'Southwest', 'West', 'International'));

-- 3. retail.categories
ALTER TABLE retail.categories
    ADD CONSTRAINT uq_categories_name UNIQUE (category_name),
    ADD CONSTRAINT uq_categories_slug UNIQUE (category_slug),
    ADD CONSTRAINT fk_categories_parent
        FOREIGN KEY (parent_category_id) REFERENCES retail.categories(category_id)
        ON DELETE SET NULL ON UPDATE CASCADE;

-- 4. retail.products
ALTER TABLE retail.products
    ADD CONSTRAINT uq_products_sku UNIQUE (sku),
    ADD CONSTRAINT fk_products_category
        FOREIGN KEY (category_id) REFERENCES retail.categories(category_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_products_cost CHECK (unit_cost >= 0),
    ADD CONSTRAINT chk_products_price CHECK (unit_price > 0),
    ADD CONSTRAINT chk_products_tax_rate CHECK (tax_rate >= 0 AND tax_rate <= 0.5000),
    ADD CONSTRAINT chk_products_weight CHECK (weight_kg IS NULL OR weight_kg >= 0);

-- 5. retail.suppliers
ALTER TABLE retail.suppliers
    ADD CONSTRAINT uq_suppliers_code UNIQUE (supplier_code),
    ADD CONSTRAINT chk_suppliers_lead_time CHECK (lead_time_days > 0),
    ADD CONSTRAINT chk_suppliers_reliability CHECK (reliability_score >= 0 AND reliability_score <= 5.00);

-- 6. retail.product_suppliers
ALTER TABLE retail.product_suppliers
    ADD CONSTRAINT fk_product_suppliers_product
        FOREIGN KEY (product_id) REFERENCES retail.products(product_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT fk_product_suppliers_supplier
        FOREIGN KEY (supplier_id) REFERENCES retail.suppliers(supplier_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_ps_supply_cost CHECK (supply_cost >= 0),
    ADD CONSTRAINT chk_ps_min_qty CHECK (min_order_qty > 0),
    ADD CONSTRAINT chk_ps_lead_time CHECK (lead_time_days > 0);

-- 7. retail.warehouses
ALTER TABLE retail.warehouses
    ADD CONSTRAINT uq_warehouses_code UNIQUE (warehouse_code),
    ADD CONSTRAINT chk_warehouses_region CHECK (region IN ('Northeast', 'Southeast', 'Midwest', 'Southwest', 'West', 'International')),
    ADD CONSTRAINT chk_warehouses_capacity CHECK (capacity_units > 0);

-- 8. retail.inventory
ALTER TABLE retail.inventory
    ADD CONSTRAINT uq_inventory_warehouse_product UNIQUE (warehouse_id, product_id),
    ADD CONSTRAINT fk_inventory_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES retail.warehouses(warehouse_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT fk_inventory_product
        FOREIGN KEY (product_id) REFERENCES retail.products(product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_inventory_on_hand CHECK (quantity_on_hand >= 0),
    ADD CONSTRAINT chk_inventory_reserved CHECK (quantity_reserved >= 0),
    ADD CONSTRAINT chk_inventory_reserved_le_on_hand CHECK (quantity_reserved <= quantity_on_hand),
    ADD CONSTRAINT chk_inventory_reorder_level CHECK (reorder_level >= 0),
    ADD CONSTRAINT chk_inventory_reorder_qty CHECK (reorder_quantity > 0);

-- 9. retail.inventory_movements
ALTER TABLE retail.inventory_movements
    ADD CONSTRAINT fk_movements_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES retail.warehouses(warehouse_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT fk_movements_product
        FOREIGN KEY (product_id) REFERENCES retail.products(product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_movements_type CHECK (
        movement_type IN ('restock', 'sale', 'reservation', 'release', 'return_restock', 'transfer_in', 'transfer_out', 'adjustment')
    ),
    ADD CONSTRAINT chk_movements_qty_nonzero CHECK (quantity_change <> 0),
    ADD CONSTRAINT chk_movements_qty_before CHECK (quantity_before >= 0),
    ADD CONSTRAINT chk_movements_qty_after CHECK (quantity_after >= 0);

-- 10. retail.orders
ALTER TABLE retail.orders
    ADD CONSTRAINT uq_orders_number UNIQUE (order_number),
    ADD CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_id) REFERENCES retail.customers(customer_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT fk_orders_address
        FOREIGN KEY (shipping_address_id) REFERENCES retail.customer_addresses(address_id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    ADD CONSTRAINT fk_orders_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES retail.warehouses(warehouse_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_orders_status CHECK (
        order_status IN ('pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled', 'refunded')
    ),
    ADD CONSTRAINT chk_orders_subtotal CHECK (subtotal_amount >= 0),
    ADD CONSTRAINT chk_orders_discount CHECK (discount_amount >= 0),
    ADD CONSTRAINT chk_orders_tax CHECK (tax_amount >= 0),
    ADD CONSTRAINT chk_orders_shipping CHECK (shipping_cost >= 0),
    ADD CONSTRAINT chk_orders_total CHECK (total_amount >= 0);

-- 11. retail.order_items
ALTER TABLE retail.order_items
    ADD CONSTRAINT uq_order_items_order_product UNIQUE (order_id, product_id),
    ADD CONSTRAINT fk_order_items_order
        FOREIGN KEY (order_id) REFERENCES retail.orders(order_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT fk_order_items_product
        FOREIGN KEY (product_id) REFERENCES retail.products(product_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_order_items_qty CHECK (quantity > 0),
    ADD CONSTRAINT chk_order_items_price CHECK (unit_price >= 0),
    ADD CONSTRAINT chk_order_items_cost CHECK (unit_cost >= 0),
    ADD CONSTRAINT chk_order_items_discount CHECK (discount_amount >= 0),
    ADD CONSTRAINT chk_order_items_tax CHECK (tax_amount >= 0),
    ADD CONSTRAINT chk_order_items_line_total CHECK (line_total >= 0);

-- 12. retail.payments
ALTER TABLE retail.payments
    ADD CONSTRAINT uq_payments_idempotency UNIQUE (idempotency_key),
    ADD CONSTRAINT uq_payments_tx_ref UNIQUE (transaction_ref),
    ADD CONSTRAINT fk_payments_order
        FOREIGN KEY (order_id) REFERENCES retail.orders(order_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_payments_method CHECK (
        payment_method IN ('credit_card', 'debit_card', 'upi', 'net_banking', 'wallet', 'cod')
    ),
    ADD CONSTRAINT chk_payments_status CHECK (
        payment_status IN ('pending', 'completed', 'failed', 'refunded', 'partially_refunded')
    ),
    ADD CONSTRAINT chk_payments_amount CHECK (amount > 0);

-- 13. retail.shipments
ALTER TABLE retail.shipments
    ADD CONSTRAINT uq_shipments_tracking UNIQUE (tracking_number),
    ADD CONSTRAINT fk_shipments_order
        FOREIGN KEY (order_id) REFERENCES retail.orders(order_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT fk_shipments_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES retail.warehouses(warehouse_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_shipments_status CHECK (
        shipment_status IN ('preparing', 'in_transit', 'out_for_delivery', 'delivered', 'delayed', 'returned')
    ),
    ADD CONSTRAINT chk_shipments_cost CHECK (shipping_cost >= 0);

-- 14. retail.returns
ALTER TABLE retail.returns
    ADD CONSTRAINT fk_returns_order
        FOREIGN KEY (order_id) REFERENCES retail.orders(order_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT fk_returns_customer
        FOREIGN KEY (customer_id) REFERENCES retail.customers(customer_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_returns_status CHECK (
        return_status IN ('requested', 'approved', 'received', 'refunded', 'rejected')
    ),
    ADD CONSTRAINT chk_returns_reason CHECK (
        return_reason IN ('defective', 'wrong_item', 'not_as_described', 'changed_mind', 'damaged_in_transit', 'late_delivery')
    ),
    ADD CONSTRAINT chk_returns_refund CHECK (refund_amount >= 0);

-- 15. retail.return_items
ALTER TABLE retail.return_items
    ADD CONSTRAINT uq_return_items_return_order_item UNIQUE (return_id, order_item_id),
    ADD CONSTRAINT fk_return_items_return
        FOREIGN KEY (return_id) REFERENCES retail.returns(return_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT fk_return_items_order_item
        FOREIGN KEY (order_item_id) REFERENCES retail.order_items(order_item_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    ADD CONSTRAINT chk_return_items_qty CHECK (quantity_returned > 0),
    ADD CONSTRAINT chk_return_items_refund CHECK (refund_amount >= 0),
    ADD CONSTRAINT chk_return_items_condition CHECK (
        condition_status IN ('unopened', 'opened_good', 'damaged', 'defective')
    );

-- 16. retail.reviews
ALTER TABLE retail.reviews
    ADD CONSTRAINT uq_reviews_product_customer_order UNIQUE (product_id, customer_id, order_id),
    ADD CONSTRAINT fk_reviews_product
        FOREIGN KEY (product_id) REFERENCES retail.products(product_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT fk_reviews_customer
        FOREIGN KEY (customer_id) REFERENCES retail.customers(customer_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT fk_reviews_order
        FOREIGN KEY (order_id) REFERENCES retail.orders(order_id)
        ON DELETE SET NULL ON UPDATE CASCADE,
    ADD CONSTRAINT chk_reviews_rating CHECK (rating BETWEEN 1 AND 5);

-- 17. retail.discounts
ALTER TABLE retail.discounts
    ADD CONSTRAINT uq_discounts_code UNIQUE (discount_code),
    ADD CONSTRAINT chk_discounts_type CHECK (discount_type IN ('percentage', 'fixed_amount')),
    ADD CONSTRAINT chk_discounts_value CHECK (discount_value > 0),
    ADD CONSTRAINT chk_discounts_pct_cap CHECK (discount_type <> 'percentage' OR discount_value <= 90.00),
    ADD CONSTRAINT chk_discounts_min_order CHECK (min_order_amount >= 0),
    ADD CONSTRAINT chk_discounts_max_disc CHECK (max_discount_amount IS NULL OR max_discount_amount > 0),
    ADD CONSTRAINT chk_discounts_window CHECK (ends_at > starts_at);

-- 18. retail.product_discounts
ALTER TABLE retail.product_discounts
    ADD CONSTRAINT fk_product_discounts_product
        FOREIGN KEY (product_id) REFERENCES retail.products(product_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT fk_product_discounts_discount
        FOREIGN KEY (discount_id) REFERENCES retail.discounts(discount_id)
        ON DELETE CASCADE ON UPDATE CASCADE;

-- 19. retail.stock_alerts
ALTER TABLE retail.stock_alerts
    ADD CONSTRAINT fk_stock_alerts_warehouse
        FOREIGN KEY (warehouse_id) REFERENCES retail.warehouses(warehouse_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT fk_stock_alerts_product
        FOREIGN KEY (product_id) REFERENCES retail.products(product_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    ADD CONSTRAINT chk_stock_alerts_type CHECK (alert_type IN ('low_stock', 'out_of_stock')),
    ADD CONSTRAINT chk_stock_alerts_avail CHECK (current_available >= 0),
    ADD CONSTRAINT chk_stock_alerts_reorder CHECK (reorder_level >= 0),
    ADD CONSTRAINT chk_stock_alerts_status CHECK (alert_status IN ('open', 'acknowledged', 'resolved'));

-- 20. audit.audit_logs
ALTER TABLE audit.audit_logs
    ADD CONSTRAINT chk_audit_action CHECK (action IN ('INSERT', 'UPDATE', 'DELETE'));
