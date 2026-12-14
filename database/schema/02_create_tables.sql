-- ============================================================================
-- RetailIQ: 02_create_tables.sql
-- Purpose : Create all 20 normalized (3NF) tables across retail and audit schemas.
--           Foreign keys and cross-column constraints are applied in 03_constraints.sql.
-- ============================================================================

-- 1. Customers
CREATE TABLE IF NOT EXISTS retail.customers (
    customer_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_code   VARCHAR(20)  NOT NULL,
    first_name      VARCHAR(80)  NOT NULL,
    last_name       VARCHAR(80)  NOT NULL,
    email           VARCHAR(255) NOT NULL,
    phone           VARCHAR(30),
    date_of_birth   DATE,
    customer_tier   VARCHAR(20)  NOT NULL DEFAULT 'standard',
    is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- 2. Customer Addresses
CREATE TABLE IF NOT EXISTS retail.customer_addresses (
    address_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id     BIGINT       NOT NULL,
    address_type    VARCHAR(20)  NOT NULL DEFAULT 'shipping',
    street_line1    VARCHAR(200) NOT NULL,
    street_line2    VARCHAR(200),
    city            VARCHAR(100) NOT NULL,
    state_province  VARCHAR(100) NOT NULL,
    postal_code     VARCHAR(20)  NOT NULL,
    country_code    CHAR(2)      NOT NULL DEFAULT 'US',
    region          VARCHAR(50)  NOT NULL,
    is_default      BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- 3. Categories (hierarchical self-referencing)
CREATE TABLE IF NOT EXISTS retail.categories (
    category_id         INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_category_id  INT,
    category_name       VARCHAR(100) NOT NULL,
    category_slug       VARCHAR(120) NOT NULL,
    description         TEXT,
    is_active           BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- 4. Products (includes JSONB attributes and generated tsvector for full-text search)
CREATE TABLE IF NOT EXISTS retail.products (
    product_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sku             VARCHAR(40)    NOT NULL,
    product_name    VARCHAR(200)   NOT NULL,
    category_id     INT            NOT NULL,
    brand           VARCHAR(100)   NOT NULL,
    description     TEXT,
    unit_cost       NUMERIC(12, 2) NOT NULL,
    unit_price      NUMERIC(12, 2) NOT NULL,
    tax_rate        NUMERIC(5, 4)  NOT NULL DEFAULT 0.0800,
    weight_kg       NUMERIC(8, 3),
    attributes      JSONB          NOT NULL DEFAULT '{}'::jsonb,
    search_vector   TSVECTOR GENERATED ALWAYS AS (
                        to_tsvector(
                            'english',
                            COALESCE(product_name, '') || ' ' ||
                            COALESCE(brand, '') || ' ' ||
                            COALESCE(description, '')
                        )
                    ) STORED,
    is_active       BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 5. Suppliers
CREATE TABLE IF NOT EXISTS retail.suppliers (
    supplier_id       INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    supplier_code     VARCHAR(20)   NOT NULL,
    supplier_name     VARCHAR(150)  NOT NULL,
    contact_name      VARCHAR(120),
    contact_email     VARCHAR(255)  NOT NULL,
    phone             VARCHAR(30),
    country_code      CHAR(2)       NOT NULL DEFAULT 'US',
    lead_time_days    INT           NOT NULL DEFAULT 7,
    reliability_score NUMERIC(3, 2) NOT NULL DEFAULT 4.00,
    is_active         BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at        TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- 6. Product-Suppliers (many-to-many with composite primary key)
CREATE TABLE IF NOT EXISTS retail.product_suppliers (
    product_id      BIGINT         NOT NULL,
    supplier_id     INT            NOT NULL,
    supplier_sku    VARCHAR(50)    NOT NULL,
    supply_cost     NUMERIC(12, 2) NOT NULL,
    min_order_qty   INT            NOT NULL DEFAULT 10,
    lead_time_days  INT            NOT NULL DEFAULT 7,
    is_primary      BOOLEAN        NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    PRIMARY KEY (product_id, supplier_id)
);

-- 7. Warehouses
CREATE TABLE IF NOT EXISTS retail.warehouses (
    warehouse_id    INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    warehouse_code  VARCHAR(20)  NOT NULL,
    warehouse_name  VARCHAR(120) NOT NULL,
    city            VARCHAR(100) NOT NULL,
    state_province  VARCHAR(100) NOT NULL,
    country_code    CHAR(2)      NOT NULL DEFAULT 'US',
    region          VARCHAR(50)  NOT NULL,
    capacity_units  INT          NOT NULL,
    is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- 8. Inventory
CREATE TABLE IF NOT EXISTS retail.inventory (
    inventory_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    warehouse_id      INT         NOT NULL,
    product_id        BIGINT      NOT NULL,
    quantity_on_hand  INT         NOT NULL DEFAULT 0,
    quantity_reserved INT         NOT NULL DEFAULT 0,
    reorder_level     INT         NOT NULL DEFAULT 20,
    reorder_quantity  INT         NOT NULL DEFAULT 100,
    last_restocked_at TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9. Inventory Movements
CREATE TABLE IF NOT EXISTS retail.inventory_movements (
    movement_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    warehouse_id    INT          NOT NULL,
    product_id      BIGINT       NOT NULL,
    movement_type   VARCHAR(30)  NOT NULL,
    quantity_change INT          NOT NULL,
    quantity_before INT          NOT NULL,
    quantity_after  INT          NOT NULL,
    reference_type  VARCHAR(30),
    reference_id    BIGINT,
    notes           TEXT,
    created_by      VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- 10. Orders
-- Intentional denormalization: subtotal_amount, discount_amount, tax_amount, and total_amount
-- are stored at order header level for fast financial reporting and reconciliation.
CREATE TABLE IF NOT EXISTS retail.orders (
    order_id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_number        VARCHAR(30)    NOT NULL,
    customer_id         BIGINT         NOT NULL,
    shipping_address_id BIGINT,
    warehouse_id        INT            NOT NULL,
    order_status        VARCHAR(20)    NOT NULL DEFAULT 'pending',
    order_date          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    subtotal_amount     NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    discount_amount     NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    tax_amount          NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    shipping_cost       NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
    total_amount        NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    currency_code       CHAR(3)        NOT NULL DEFAULT 'USD',
    notes               TEXT,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 11. Order Items
-- unit_price and unit_cost capture point-in-time historical pricing/costing at order placement.
CREATE TABLE IF NOT EXISTS retail.order_items (
    order_item_id   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id        BIGINT         NOT NULL,
    product_id      BIGINT         NOT NULL,
    quantity        INT            NOT NULL,
    unit_price      NUMERIC(12, 2) NOT NULL,
    unit_cost       NUMERIC(12, 2) NOT NULL,
    discount_amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    tax_amount      NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    line_total      NUMERIC(12, 2) NOT NULL,
    created_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 12. Payments
CREATE TABLE IF NOT EXISTS retail.payments (
    payment_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id        BIGINT         NOT NULL,
    idempotency_key VARCHAR(100)   NOT NULL,
    payment_method  VARCHAR(30)    NOT NULL,
    payment_status  VARCHAR(20)    NOT NULL DEFAULT 'pending',
    amount          NUMERIC(12, 2) NOT NULL,
    currency_code   CHAR(3)        NOT NULL DEFAULT 'USD',
    transaction_ref VARCHAR(100),
    paid_at         TIMESTAMPTZ,
    failure_reason  VARCHAR(255),
    created_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 13. Shipments
CREATE TABLE IF NOT EXISTS retail.shipments (
    shipment_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id             BIGINT         NOT NULL,
    warehouse_id         INT            NOT NULL,
    carrier              VARCHAR(60)    NOT NULL,
    tracking_number      VARCHAR(80),
    shipment_status      VARCHAR(25)    NOT NULL DEFAULT 'preparing',
    shipping_cost        NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
    shipped_at           TIMESTAMPTZ,
    promised_delivery_at TIMESTAMPTZ,
    delivered_at         TIMESTAMPTZ,
    created_at           TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 14. Returns
CREATE TABLE IF NOT EXISTS retail.returns (
    return_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id      BIGINT         NOT NULL,
    customer_id   BIGINT         NOT NULL,
    return_status VARCHAR(25)    NOT NULL DEFAULT 'requested',
    return_reason VARCHAR(100)   NOT NULL,
    refund_amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    requested_at  TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    processed_at  TIMESTAMPTZ,
    notes         TEXT,
    created_at    TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 15. Return Items
CREATE TABLE IF NOT EXISTS retail.return_items (
    return_item_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    return_id         BIGINT         NOT NULL,
    order_item_id     BIGINT         NOT NULL,
    quantity_returned INT            NOT NULL,
    refund_amount     NUMERIC(12, 2) NOT NULL,
    condition_status  VARCHAR(30)    NOT NULL DEFAULT 'unopened',
    restocked         BOOLEAN        NOT NULL DEFAULT FALSE,
    created_at        TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 16. Reviews
CREATE TABLE IF NOT EXISTS retail.reviews (
    review_id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id           BIGINT      NOT NULL,
    customer_id          BIGINT      NOT NULL,
    order_id             BIGINT,
    rating               SMALLINT    NOT NULL,
    review_title         VARCHAR(150),
    review_body          TEXT,
    is_verified_purchase BOOLEAN     NOT NULL DEFAULT FALSE,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 17. Discounts
CREATE TABLE IF NOT EXISTS retail.discounts (
    discount_id         INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    discount_code       VARCHAR(40)    NOT NULL,
    discount_name       VARCHAR(120)   NOT NULL,
    discount_type       VARCHAR(20)    NOT NULL,
    discount_value      NUMERIC(10, 2) NOT NULL,
    min_order_amount    NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    max_discount_amount NUMERIC(12, 2),
    starts_at           TIMESTAMPTZ    NOT NULL,
    ends_at             TIMESTAMPTZ    NOT NULL,
    is_active           BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);

-- 18. Product Discounts (composite primary key)
CREATE TABLE IF NOT EXISTS retail.product_discounts (
    product_id  BIGINT      NOT NULL,
    discount_id INT         NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (product_id, discount_id)
);

-- 19. Stock Alerts
CREATE TABLE IF NOT EXISTS retail.stock_alerts (
    alert_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    warehouse_id      INT         NOT NULL,
    product_id        BIGINT      NOT NULL,
    alert_type        VARCHAR(25) NOT NULL,
    current_available INT         NOT NULL,
    reorder_level     INT         NOT NULL,
    alert_status      VARCHAR(20) NOT NULL DEFAULT 'open',
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at       TIMESTAMPTZ
);

-- 20. Audit Logs
CREATE TABLE IF NOT EXISTS audit.audit_logs (
    audit_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    schema_name VARCHAR(64)  NOT NULL,
    table_name  VARCHAR(64)  NOT NULL,
    record_id   VARCHAR(100) NOT NULL,
    action      VARCHAR(10)  NOT NULL,
    old_values  JSONB,
    new_values  JSONB,
    changed_by  VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
    client_addr INET         DEFAULT inet_client_addr(),
    changed_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
