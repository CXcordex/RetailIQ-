# RetailIQ Data Dictionary

This document provides the complete schema, table, and column reference for all 20 tables across the `retail` and `audit` schemas, plus the partitioned `analytics.fact_order_events` table.

---

## Schema: `retail`

### 1. `retail.customers`
Master customer registry with tier classification and lifecycle status.
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `customer_id` | `BIGINT` | NO | Identity | Primary Key |
| `customer_code` | `VARCHAR(20)` | NO | — | Unique business identifier (`CUST-000001`) |
| `first_name` | `VARCHAR(80)` | NO | — | Customer first name |
| `last_name` | `VARCHAR(80)` | NO | — | Customer last name |
| `email` | `VARCHAR(255)` | NO | — | Unique email address (masked in `security.v_customers_masked`) |
| `phone` | `VARCHAR(30)` | YES | `NULL` | Contact phone number |
| `date_of_birth` | `DATE` | YES | `NULL` | Date of birth |
| `customer_tier` | `VARCHAR(20)` | NO | `'standard'` | CHECK: `standard`, `silver`, `gold`, `platinum` |
| `is_active` | `BOOLEAN` | NO | `TRUE` | Account active flag |
| `created_at` | `TIMESTAMPTZ` | NO | `NOW()` | Creation timestamp |
| `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Auto-updated via trigger |

### 2. `retail.customer_addresses`
Normalized billing and shipping addresses (RLS-enabled).
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `address_id` | `BIGINT` | NO | Identity | Primary Key |
| `customer_id` | `BIGINT` | NO | — | FK -> `retail.customers(customer_id)` ON DELETE CASCADE |
| `address_type` | `VARCHAR(20)` | NO | `'shipping'` | CHECK: `billing`, `shipping` |
| `street_line1` | `VARCHAR(200)` | NO | — | Street address line 1 |
| `street_line2` | `VARCHAR(200)` | YES | `NULL` | Street address line 2 |
| `city` | `VARCHAR(100)` | NO | — | City |
| `state_province` | `VARCHAR(100)` | NO | — | State or province |
| `postal_code` | `VARCHAR(20)` | NO | — | Postal/ZIP code |
| `country_code` | `CHAR(2)` | NO | `'US'` | ISO 3166-1 alpha-2 country code |
| `region` | `VARCHAR(50)` | NO | — | CHECK: `Northeast`, `Southeast`, `Midwest`, `Southwest`, `West`, `International` |
| `is_default` | `BOOLEAN` | NO | `FALSE` | Default address flag |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 3. `retail.categories`
Hierarchical product taxonomy supporting parent-child category trees.
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `category_id` | `INT` | NO | Identity | Primary Key |
| `parent_category_id` | `INT` | YES | `NULL` | Self-FK -> `retail.categories(category_id)` ON DELETE SET NULL |
| `category_name` | `VARCHAR(100)` | NO | — | Unique category name |
| `category_slug` | `VARCHAR(120)` | NO | — | Unique URL-safe slug |
| `description` | `TEXT` | YES | `NULL` | Category description |
| `is_active` | `BOOLEAN` | NO | `TRUE` | Active flag |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 4. `retail.products`
Product catalog with unit economics, JSONB attributes, and generated full-text search vector.
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `product_id` | `BIGINT` | NO | Identity | Primary Key |
| `sku` | `VARCHAR(40)` | NO | — | Unique Stock Keeping Unit |
| `product_name` | `VARCHAR(200)` | NO | — | Product title |
| `category_id` | `INT` | NO | — | FK -> `retail.categories(category_id)` ON DELETE RESTRICT |
| `brand` | `VARCHAR(100)` | NO | — | Manufacturer/brand |
| `description` | `TEXT` | YES | `NULL` | Product description |
| `unit_cost` | `NUMERIC(12,2)` | NO | — | CHECK `>= 0` |
| `unit_price` | `NUMERIC(12,2)` | NO | — | CHECK `> 0` |
| `tax_rate` | `NUMERIC(5,4)` | NO | `0.0800` | CHECK `0 <= tax_rate <= 0.5000` |
| `weight_kg` | `NUMERIC(8,3)` | YES | `NULL` | CHECK `>= 0` |
| `attributes` | `JSONB` | NO | `'{}'` | Flexible specs (`color`, `warranty_months`, `eco_certified`, `edition`); GIN-indexed |
| `search_vector` | `TSVECTOR` | YES | Generated | `STORED` generated English tsvector; GIN-indexed |
| `is_active` | `BOOLEAN` | NO | `TRUE` | Active catalog flag |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 5. `retail.suppliers`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `supplier_id` | `INT` | NO | Identity | Primary Key |
| `supplier_code` | `VARCHAR(20)` | NO | — | Unique vendor code |
| `supplier_name` | `VARCHAR(150)` | NO | — | Vendor name |
| `contact_name` | `VARCHAR(120)` | YES | `NULL` | Primary contact |
| `contact_email` | `VARCHAR(255)` | NO | — | Vendor email |
| `phone` | `VARCHAR(30)` | YES | `NULL` | Vendor phone |
| `country_code` | `CHAR(2)` | NO | `'US'` | ISO country code |
| `lead_time_days` | `INT` | NO | `7` | CHECK `> 0` |
| `reliability_score` | `NUMERIC(3,2)` | NO | `4.00` | CHECK `0.00 <= score <= 5.00` |
| `is_active` | `BOOLEAN` | NO | `TRUE` | Active vendor flag |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 6. `retail.product_suppliers`
Many-to-many product-to-supplier mapping with composite PK `(product_id, supplier_id)`.
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `product_id` | `BIGINT` | NO | — | Composite PK, FK -> `retail.products` ON DELETE CASCADE |
| `supplier_id` | `INT` | NO | — | Composite PK, FK -> `retail.suppliers` ON DELETE RESTRICT |
| `supplier_sku` | `VARCHAR(50)` | NO | — | Vendor-side SKU |
| `supply_cost` | `NUMERIC(12,2)` | NO | — | CHECK `>= 0` |
| `min_order_qty` | `INT` | NO | `10` | CHECK `> 0` |
| `lead_time_days` | `INT` | NO | `7` | CHECK `> 0` |
| `is_primary` | `BOOLEAN` | NO | `FALSE` | Primary vendor indicator |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 7. `retail.warehouses`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `warehouse_id` | `INT` | NO | Identity | Primary Key |
| `warehouse_code` | `VARCHAR(20)` | NO | — | Unique hub code (`WH-NE-01`) |
| `warehouse_name` | `VARCHAR(120)` | NO | — | Hub name |
| `city`, `state_province` | `VARCHAR(100)` | NO | — | Location |
| `country_code` | `CHAR(2)` | NO | `'US'` | Country |
| `region` | `VARCHAR(50)` | NO | — | CHECK region enum |
| `capacity_units` | `INT` | NO | — | CHECK `> 0` |
| `is_active` | `BOOLEAN` | NO | `TRUE` | Active flag |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 8. `retail.inventory`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `inventory_id` | `BIGINT` | NO | Identity | Primary Key |
| `warehouse_id` | `INT` | NO | — | Unique with `product_id`, FK -> `retail.warehouses` |
| `product_id` | `BIGINT` | NO | — | Unique with `warehouse_id`, FK -> `retail.products` |
| `quantity_on_hand` | `INT` | NO | `0` | CHECK `>= 0` |
| `quantity_reserved` | `INT` | NO | `0` | CHECK `0 <= quantity_reserved <= quantity_on_hand` |
| `reorder_level` | `INT` | NO | `20` | CHECK `>= 0` |
| `reorder_quantity` | `INT` | NO | `100` | CHECK `> 0` |
| `last_restocked_at` | `TIMESTAMPTZ` | YES | `NULL` | Last restock time |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 9. `retail.inventory_movements`
Immutable stock movement ledger.
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `movement_id` | `BIGINT` | NO | Identity | Primary Key |
| `warehouse_id` | `INT` | NO | — | FK -> `retail.warehouses` |
| `product_id` | `BIGINT` | NO | — | FK -> `retail.products` |
| `movement_type` | `VARCHAR(30)` | NO | — | `restock`, `sale`, `reservation`, `release`, `return_restock`, `transfer_in`, `transfer_out`, `adjustment` |
| `quantity_change` | `INT` | NO | — | CHECK `<> 0` |
| `quantity_before` | `INT` | NO | — | CHECK `>= 0` |
| `quantity_after` | `INT` | NO | — | CHECK `>= 0` |
| `reference_type` / `reference_id` | `VARCHAR(30)` / `BIGINT` | YES | `NULL` | Source document reference |
| `notes` | `TEXT` | YES | `NULL` | Audit note |
| `created_by` | `VARCHAR(100)` | NO | `CURRENT_USER` | Executing role |
| `created_at` | `TIMESTAMPTZ` | NO | `NOW()` | Event timestamp |

### 10. `retail.orders`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `order_id` | `BIGINT` | NO | Identity | Primary Key |
| `order_number` | `VARCHAR(30)` | NO | — | Unique order number |
| `customer_id` | `BIGINT` | NO | — | FK -> `retail.customers` |
| `shipping_address_id` | `BIGINT` | YES | `NULL` | FK -> `retail.customer_addresses` ON DELETE SET NULL |
| `warehouse_id` | `INT` | NO | — | FK -> `retail.warehouses` |
| `order_status` | `VARCHAR(20)` | NO | `'pending'` | `pending`, `confirmed`, `processing`, `shipped`, `delivered`, `cancelled`, `refunded` |
| `order_date` | `TIMESTAMPTZ` | NO | `NOW()` | Order placement timestamp |
| `subtotal_amount`, `discount_amount`, `tax_amount`, `total_amount` | `NUMERIC(12,2)` | NO | `0.00` | CHECK `>= 0` (intentional denormalization) |
| `shipping_cost` | `NUMERIC(10,2)` | NO | `0.00` | CHECK `>= 0` |
| `currency_code` | `CHAR(3)` | NO | `'USD'` | ISO currency |
| `notes` | `TEXT` | YES | `NULL` | Order notes |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 11. `retail.order_items`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `order_item_id` | `BIGINT` | NO | Identity | Primary Key |
| `order_id` | `BIGINT` | NO | — | FK -> `retail.orders` ON DELETE CASCADE; Unique with `product_id` |
| `product_id` | `BIGINT` | NO | — | FK -> `retail.products` ON DELETE RESTRICT |
| `quantity` | `INT` | NO | — | CHECK `> 0` |
| `unit_price`, `unit_cost` | `NUMERIC(12,2)` | NO | — | Historical point-in-time price/cost |
| `discount_amount`, `tax_amount`, `line_total` | `NUMERIC(12,2)` | NO | `0.00` | Line financials |
| `created_at` | `TIMESTAMPTZ` | NO | `NOW()` | Creation timestamp |

### 12. `retail.payments`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `payment_id` | `BIGINT` | NO | Identity | Primary Key |
| `order_id` | `BIGINT` | NO | — | FK -> `retail.orders` |
| `idempotency_key` | `VARCHAR(100)` | NO | — | Unique key preventing duplicate charges |
| `payment_method` | `VARCHAR(30)` | NO | — | `credit_card`, `debit_card`, `upi`, `net_banking`, `wallet`, `cod` |
| `payment_status` | `VARCHAR(20)` | NO | `'pending'` | `pending`, `completed`, `failed`, `refunded`, `partially_refunded` |
| `amount` | `NUMERIC(12,2)` | NO | — | CHECK `> 0` |
| `currency_code` | `CHAR(3)` | NO | `'USD'` | ISO currency |
| `transaction_ref` | `VARCHAR(100)` | YES | `NULL` | Unique gateway reference |
| `paid_at` | `TIMESTAMPTZ` | YES | `NULL` | Settlement timestamp |
| `failure_reason` | `VARCHAR(255)` | YES | `NULL` | Gateway decline reason |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 13. `retail.shipments`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `shipment_id` | `BIGINT` | NO | Identity | Primary Key |
| `order_id` | `BIGINT` | NO | — | FK -> `retail.orders` |
| `warehouse_id` | `INT` | NO | — | FK -> `retail.warehouses` |
| `carrier` | `VARCHAR(60)` | NO | — | Carrier name |
| `tracking_number` | `VARCHAR(80)` | YES | `NULL` | Unique tracking number |
| `shipment_status` | `VARCHAR(25)` | NO | `'preparing'` | `preparing`, `in_transit`, `out_for_delivery`, `delivered`, `delayed`, `returned` |
| `shipping_cost` | `NUMERIC(10,2)` | NO | `0.00` | CHECK `>= 0` |
| `shipped_at`, `promised_delivery_at`, `delivered_at` | `TIMESTAMPTZ` | YES | `NULL` | SLA timestamps |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | NO | `NOW()` | Lifecycle timestamps |

### 14–19. `returns`, `return_items`, `reviews`, `discounts`, `product_discounts`, `stock_alerts`
- `retail.returns`: `return_id` (PK), `order_id` (FK), `customer_id` (FK), `return_status`, `return_reason`, `refund_amount`, `requested_at`, `processed_at`, `notes`, `created_at`, `updated_at`.
- `retail.return_items`: `return_item_id` (PK), `return_id` (FK), `order_item_id` (FK), `quantity_returned`, `refund_amount`, `condition_status`, `restocked`, `created_at`.
- `retail.reviews`: `review_id` (PK), `product_id` (FK), `customer_id` (FK), `order_id` (FK), `rating` (1–5), `review_title`, `review_body`, `is_verified_purchase`, `created_at`, `updated_at`.
- `retail.discounts`: `discount_id` (PK), `discount_code` (UK), `discount_name`, `discount_type`, `discount_value`, `min_order_amount`, `max_discount_amount`, `starts_at`, `ends_at`, `is_active`, `created_at`, `updated_at`.
- `retail.product_discounts`: Composite PK `(product_id, discount_id)`.
- `retail.stock_alerts`: `alert_id` (PK), `warehouse_id` (FK), `product_id` (FK), `alert_type`, `current_available`, `reorder_level`, `alert_status`, `created_at`, `resolved_at`.

---

## Schema: `audit`

### 20. `audit.audit_logs`
| Column | Type | Nullable | Default | Constraints / Notes |
| :--- | :--- | :--- | :--- | :--- |
| `audit_id` | `BIGINT` | NO | Identity | Primary Key |
| `schema_name` | `VARCHAR(64)` | NO | — | Audited schema |
| `table_name` | `VARCHAR(64)` | NO | — | Audited table |
| `record_id` | `VARCHAR(100)` | NO | — | Primary key of mutated row |
| `action` | `VARCHAR(10)` | NO | — | CHECK: `INSERT`, `UPDATE`, `DELETE` |
| `old_values` | `JSONB` | YES | `NULL` | Prior column snapshot |
| `new_values` | `JSONB` | YES | `NULL` | New column snapshot; GIN-indexed |
| `changed_by` | `VARCHAR(100)` | NO | `CURRENT_USER` | Database role |
| `client_addr` | `INET` | YES | `inet_client_addr()` | Client IP |
| `changed_at` | `TIMESTAMPTZ` | NO | `NOW()` | Event timestamp |
