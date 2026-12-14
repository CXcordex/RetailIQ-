# RetailIQ System Architecture

## 1. Overview

**RetailIQ** is a database-centric retail operations and business intelligence engine built on PostgreSQL 17. All domain invariants, transactional state transitions, audit trails, security policies, and analytical aggregations live natively inside the database using SQL and PL/pgSQL.

## 2. Logical Architecture

```mermaid
flowchart TB
    subgraph Clients["Client & BI Layer"]
        pgAdmin["pgAdmin 4 / DBeaver"]
        psqlCLI["psql / PowerShell Scripts"]
    end

    subgraph SecurityLayer["Security & Access Control (security schema)"]
        Roles["RBAC Roles: retail_admin, retail_analyst, inventory_manager, finance_manager, retail_readonly"]
        Masked["security.v_customers_masked"]
        RLS["Row-Level Security (customer_addresses)"]
    end

    subgraph OLTPLayer["Operational Core (retail schema)"]
        CRM["Customers & Addresses"]
        Catalog["Categories, Products, Suppliers, Discounts"]
        Inv["Warehouses, Inventory, Movements, Stock Alerts"]
        Orders["Orders, Order Items, Payments, Shipments, Returns, Reviews"]
        Procs["PL/pgSQL ACID Procedures & Triggers"]
    end

    subgraph AuditLayer["Audit Trail (audit schema)"]
        AuditLogs["audit.audit_logs (JSONB Before/After)"]
    end

    subgraph BILayer["Analytical Engine (analytics schema)"]
        Views["9 Analytical & Executive Views"]
        MVs["4 Materialized Views (Concurrent Refresh)"]
        Part["Range-Partitioned fact_order_events"]
    end

    pgAdmin --> Roles
    psqlCLI --> Roles
    Roles --> Masked
    Roles --> RLS
    Roles --> OLTPLayer
    Roles --> BILayer
    Procs --> AuditLogs
    OLTPLayer --> BILayer
```

## 3. Schema Separation

| Schema | Responsibility | Key Objects |
| :--- | :--- | :--- |
| `retail` | Normalized 3NF OLTP tables, ACID procedures, domain functions, triggers | 19 operational tables, 9 functions, 7 procedures |
| `analytics` | Reporting views, materialized views, partitioned fact table | 9 views, 4 MVs, `fact_order_events` |
| `security` | PII masking views and RLS policies | `v_customers_masked`, RLS on `customer_addresses` |
| `audit` | Immutable JSONB change-data-capture trail | `audit_logs`, audit trigger functions |

## 4. Key Architectural Decisions

1. **Normalization (3NF) with Documented Denormalization**:
   - All 20 tables are normalized to Third Normal Form (3NF).
   - **Intentional Denormalization**: `retail.orders` stores `subtotal_amount`, `discount_amount`, `tax_amount`, and `total_amount` alongside `retail.order_items`, and `retail.order_items` snapshots `unit_price` and `unit_cost` at order time. This preserves historical financial accuracy when catalog prices change and avoids scanning 300k+ line items for header-level revenue queries.
2. **Inventory Ownership Model**:
   - `sp_create_order`: reserves stock (`quantity_reserved += qty`).
   - `sp_process_payment`: converts reservation to physical deduction (`quantity_on_hand -= qty`, `quantity_reserved -= qty`).
   - `sp_cancel_order`: releases reservation (`pending`) or restocks (`confirmed`/`processing`).
   - `sp_process_return`: restocks good-condition items (`quantity_on_hand += qty`).
   - Triggers never mutate `inventory` quantities, preventing circular trigger loops.
3. **Partitioning Strategy**:
   - `analytics.fact_order_events` is range-partitioned by `event_month` into quarterly partitions (`2024_q1` through `2026_q4` + `default`) with composite PK `(event_id, event_month)` to enable partition pruning on time-bounded BI queries.
