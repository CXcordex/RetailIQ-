# RetailIQ Security Model

## 1. Role-Based Access Control (RBAC)

| Role | Purpose | Allowed Access | Restricted From |
| :--- | :--- | :--- | :--- |
| `retail_admin` | Database & schema administration (non-superuser) | Full DML/DDL on `retail`, `analytics`, `security`, `audit` | OS-level superuser actions |
| `retail_analyst` | Business Intelligence & SQL analytics | `SELECT` on `analytics.*`, `security.v_customers_masked`, non-PII `retail.*` | `retail.payments`, `retail.customers` PII (`email`, `phone`, `date_of_birth`) |
| `inventory_manager` | Warehouse & stock operations | Read/write on `inventory`, `inventory_movements`, `stock_alerts`, `product_suppliers`; RLS-filtered shipping addresses | `retail.payments`, `retail.returns`, billing addresses |
| `finance_manager` | Payment settlement, refunds, auditing | Read/write on `payments`, `returns`, `return_items`; read on `orders`, `audit.audit_logs`, `analytics.*` | Inventory & warehouse mutations |
| `retail_readonly` | Dashboards & external BI tools | `SELECT` on `analytics.*` and `security.v_customers_masked` | All `retail.*` and `audit.*` base tables; all writes |

## 2. PII Protection & Data Masking

- **Column-Level Restrictions**: `retail_analyst` is granted `SELECT (customer_id, customer_code, customer_tier, is_active, created_at)` on `retail.customers`, blocking `email`, `phone`, and `date_of_birth`.
- **Masked View (`security.v_customers_masked`)**:
  - `email`: `j***@retailiq-demo.example.com`
  - `phone`: `***-***-1234`
  - `first_name` / `last_name`: `J***` / `S***`
  - `date_of_birth`: Year only (`birth_year`)

## 3. Row-Level Security (RLS)

RLS is enabled on `retail.customer_addresses`:
- `retail_admin` and `finance_manager` have unrestricted row access.
- `inventory_manager` is restricted to `address_type = 'shipping'` rows only, preventing access to customer billing addresses.

## 4. Network & Secrets Hygiene

- PostgreSQL (`127.0.0.1:5432`) and pgAdmin (`127.0.0.1:5050`) bind exclusively to localhost in `docker-compose.yml`.
- Passwords are never hardcoded in SQL or Compose files; `.env` is gitignored and `.env.example` provides template placeholders.
