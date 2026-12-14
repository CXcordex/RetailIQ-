# RetailIQ Entity-Relationship Diagram

The diagram below illustrates all 20 tables across the `retail` and `audit` schemas, including primary keys, foreign keys, and cardinalities.

```mermaid
erDiagram
    CUSTOMERS ||--o{ CUSTOMER_ADDRESSES : "has"
    CUSTOMERS ||--o{ ORDERS : "places"
    CUSTOMERS ||--o{ RETURNS : "requests"
    CUSTOMERS ||--o{ REVIEWS : "writes"

    CUSTOMER_ADDRESSES ||--o{ ORDERS : "ships_to"

    CATEGORIES ||--o{ CATEGORIES : "parent_of"
    CATEGORIES ||--o{ PRODUCTS : "contains"

    PRODUCTS ||--o{ PRODUCT_SUPPLIERS : "sourced_by"
    SUPPLIERS ||--o{ PRODUCT_SUPPLIERS : "supplies"

    PRODUCTS ||--o{ PRODUCT_DISCOUNTS : "eligible_for"
    DISCOUNTS ||--o{ PRODUCT_DISCOUNTS : "applies_to"

    WAREHOUSES ||--o{ INVENTORY : "stores"
    PRODUCTS ||--o{ INVENTORY : "stocked_in"

    WAREHOUSES ||--o{ INVENTORY_MOVEMENTS : "tracks"
    PRODUCTS ||--o{ INVENTORY_MOVEMENTS : "moves"

    WAREHOUSES ||--o{ STOCK_ALERTS : "monitors"
    PRODUCTS ||--o{ STOCK_ALERTS : "alerts_on"

    WAREHOUSES ||--o{ ORDERS : "fulfills"
    WAREHOUSES ||--o{ SHIPMENTS : "dispatches"

    ORDERS ||--|{ ORDER_ITEMS : "contains"
    PRODUCTS ||--o{ ORDER_ITEMS : "ordered_in"

    ORDERS ||--o{ PAYMENTS : "paid_via"
    ORDERS ||--o{ SHIPMENTS : "shipped_via"
    ORDERS ||--o{ RETURNS : "has"
    ORDERS ||--o{ REVIEWS : "verified_by"
    PRODUCTS ||--o{ REVIEWS : "reviewed_in"

    RETURNS ||--|{ RETURN_ITEMS : "details"
    ORDER_ITEMS ||--o{ RETURN_ITEMS : "returned_as"

    CUSTOMERS {
        bigint customer_id PK
        varchar customer_code UK
        varchar email UK
        varchar customer_tier
        boolean is_active
    }
    CUSTOMER_ADDRESSES {
        bigint address_id PK
        bigint customer_id FK
        varchar address_type
        varchar region
        boolean is_default
    }
    CATEGORIES {
        int category_id PK
        int parent_category_id FK
        varchar category_name UK
        varchar category_slug UK
    }
    PRODUCTS {
        bigint product_id PK
        varchar sku UK
        int category_id FK
        numeric unit_cost
        numeric unit_price
        jsonb attributes
        tsvector search_vector
    }
    SUPPLIERS {
        int supplier_id PK
        varchar supplier_code UK
        int lead_time_days
        numeric reliability_score
    }
    PRODUCT_SUPPLIERS {
        bigint product_id PK,FK
        int supplier_id PK,FK
        numeric supply_cost
        boolean is_primary
    }
    WAREHOUSES {
        int warehouse_id PK
        varchar warehouse_code UK
        varchar region
        int capacity_units
    }
    INVENTORY {
        bigint inventory_id PK
        int warehouse_id FK
        bigint product_id FK
        int quantity_on_hand
        int quantity_reserved
        int reorder_level
    }
    INVENTORY_MOVEMENTS {
        bigint movement_id PK
        int warehouse_id FK
        bigint product_id FK
        varchar movement_type
        int quantity_change
    }
    ORDERS {
        bigint order_id PK
        varchar order_number UK
        bigint customer_id FK
        bigint shipping_address_id FK
        int warehouse_id FK
        varchar order_status
        numeric total_amount
    }
    ORDER_ITEMS {
        bigint order_item_id PK
        bigint order_id FK
        bigint product_id FK
        int quantity
        numeric unit_price
        numeric line_total
    }
    PAYMENTS {
        bigint payment_id PK
        bigint order_id FK
        varchar idempotency_key UK
        varchar payment_method
        varchar payment_status
        numeric amount
    }
    SHIPMENTS {
        bigint shipment_id PK
        bigint order_id FK
        int warehouse_id FK
        varchar carrier
        varchar shipment_status
        timestamptz delivered_at
    }
    RETURNS {
        bigint return_id PK
        bigint order_id FK
        bigint customer_id FK
        varchar return_status
        numeric refund_amount
    }
    RETURN_ITEMS {
        bigint return_item_id PK
        bigint return_id FK
        bigint order_item_id FK
        int quantity_returned
        numeric refund_amount
    }
    REVIEWS {
        bigint review_id PK
        bigint product_id FK
        bigint customer_id FK
        bigint order_id FK
        smallint rating
    }
    DISCOUNTS {
        int discount_id PK
        varchar discount_code UK
        varchar discount_type
        numeric discount_value
    }
    PRODUCT_DISCOUNTS {
        bigint product_id PK,FK
        int discount_id PK,FK
    }
    STOCK_ALERTS {
        bigint alert_id PK
        int warehouse_id FK
        bigint product_id FK
        varchar alert_type
        varchar alert_status
    }
    AUDIT_LOGS {
        bigint audit_id PK
        varchar schema_name
        varchar table_name
        varchar action
        jsonb old_values
        jsonb new_values
    }
```
