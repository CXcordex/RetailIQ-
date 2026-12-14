# RetailIQ – Retail Intelligence & Sales Analytics Engine

[![PostgreSQL 17](https://img.shields.io/badge/PostgreSQL-17-336791?logo=postgresql&logoColor=white)](https://www.postgresql.org/)
[![SQL / PLpgSQL](https://img.shields.io/badge/Language-SQL%20%2F%20PL%2FpgSQL-4479A1)](https://www.postgresql.org/docs/17/plpgsql.html)
[![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)](https://www.docker.com/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**RetailIQ** is a production-inspired, database-centric retail operations and business intelligence engine built with **PostgreSQL**, **PL/pgSQL**, and **Docker**. Rather than burying business logic in an application framework, RetailIQ implements ACID transactional order processing, deadlock-free inventory locking, idempotent payments, automated audit trails, row-level security, range partitioning, and 78 analytical SQL queries natively inside PostgreSQL.

---

## Business Problem

Modern retail systems frequently suffer from:
- **Oversold inventory** during concurrent checkouts due to missing row-level locks.
- **Duplicate charges** from payment gateway retries without idempotency enforcement.
- **Inconsistent BI metrics** caused by double counting when joining `orders` to `order_items` or `payments`.
- **Slow analytical dashboards** scanning unindexed or unpartitioned historical tables.
- **PII exposure** when analysts query operational customer and payment tables directly.

RetailIQ addresses all five challenges at the database layer.

---

## Key Features

- **Normalized 3NF Schema (20 Tables across 4 Schemas)**: `retail`, `analytics`, `security`, and `audit` with explicit PKs, FKs, composite keys, `CHECK` constraints, `GENERATED ALWAYS AS IDENTITY`, and `COMMENT` metadata.
- **Reproducible Synthetic Dataset (`small` & `large` profiles)**: Pure-SQL `generate_series()` + `setseed(0.42)` generating **10,000 customers**, **2,000 products**, **30 categories**, **100 suppliers**, **10 warehouses**, **100,000 orders**, **299,778 order items**, **102,473 payments**, **92,932 shipments**, **5,947 returns**, and **18,911 verified reviews** across 25 months.
- **78 Analytical Business Queries (`analytics/01..09`)**: Sales & margin growth (MoM, YoY), Pareto 80/20, recursive category rollups, RFM segmentation, M1–M6 cohort retention matrix, inventory velocity & stockout forecasting, supplier SLAs, payment anomaly detection, and a 13-KPI Executive Dashboard.
- **10 Stored Functions & 7 Transactional Procedures**: `SELECT ... FOR UPDATE` with deterministic lock ordering, idempotent `sp_process_payment`, state-machine order transitions, and capped return/refund validation.
- **Automated Triggers & JSONB Audit Trail**: Auto `updated_at`, negative-stock guards, auto-opening/auto-resolving `stock_alerts`, and JSONB before/after snapshots in `audit.audit_logs`.
- **Performance Optimization**: B-tree, partial, covering (`INCLUDE` Index-Only Scans), and GIN (`tsvector` + `jsonb`) indexes, 4 materialized views with unique indexes, and quarterly range-partitioned `analytics.fact_order_events`.
- **Least-Privilege Security**: 5 roles (`retail_admin`, `retail_analyst`, `inventory_manager`, `finance_manager`, `retail_readonly`), column-level PII restrictions, `security.v_customers_masked`, and Row-Level Security (RLS) on `retail.customer_addresses`.
- **Executable SQL Test Suite**: 7 self-asserting test files verifying schema, data integrity, functions, procedures, triggers, analytics reconciliation, and RBAC/RLS security.

---

## Architecture & ER Diagram

- Full architecture details: [docs/architecture.md](docs/architecture.md)
- Complete Mermaid ER Diagram (20 tables): [docs/er_diagram.md](docs/er_diagram.md)
- Complete Data Dictionary: [docs/data_dictionary.md](docs/data_dictionary.md)
- 50+ Technical Interview Q&A: [docs/interview_questions.md](docs/interview_questions.md)

```mermaid
flowchart LR
    OLTP["retail schema (19 OLTP tables + ACID procedures)"] --> Triggers["Triggers & JSONB Audit (audit.audit_logs)"]
    OLTP --> BI["analytics schema (9 Views, 4 MVs, Partitioned Fact Table)"]
    Security["security schema (RBAC, Masked Views, RLS)"] --> OLTP
    Security --> BI
```

---

## Quick Start (Windows PowerShell & Docker Desktop)

1. **Clone & configure environment**:
   ```powershell
   git clone https://github.com/CXcordex/RetailIQ-.git
   cd RetailIQ-
   Copy-Item .env.example .env
   ```
2. **Initialize PostgreSQL 17 & seed the `large` dataset (100k orders)**:
   ```powershell
   .\scripts\setup.ps1 -Profile large
   ```
   *(Optional: pass `-WithPgAdmin` to launch pgAdmin 4 at `http://127.0.0.1:5050`, or `-Profile small` for fast dev seeding.)*
3. **Run all 7 executable SQL test suites**:
   ```powershell
   .\scripts\run_tests.ps1
   ```
4. **Run the Executive Summary Report**:
   ```powershell
   Get-Content reports/executive_summary.sql -Raw | docker exec -i retailiq-postgres psql -U retailiq_owner -d retailiq
   ```

---

## Actual Measured Dataset & Executive KPIs (`large` profile)

| Metric | Measured Value |
| :--- | ---: |
| **Total Recognized Revenue** | \$213,965,684.52 |
| **Net Revenue (after refunds)** | \$204,283,963.06 |
| **Gross Profit** | \$81,083,001.74 |
| **Valid Orders** | 88,903 (100,000 total orders) |
| **Average Order Value (AOV)** | \$2,406.73 |
| **Active Purchasing Customers** | 9,979 (99.19% repeat rate) |
| **Payment Success Rate** | 86.76% |
| **On-Time Shipment Rate** | 60.94% |
| **Return Rate (Order-Level)** | 4.53% |

Sample CSV exports are available in [reports/sample_outputs/](reports/sample_outputs/).

---

## Measured Benchmark Highlights (`EXPLAIN (ANALYZE, BUFFERS)`)

| Workload | Baseline | Optimized | Speedup |
| :--- | ---: | ---: | ---: |
| Customer order history (`Q01`) | 42.235 ms (`Seq Scan`) | 0.681 ms (`Index Only Scan`) | **98.4% faster** |
| 90-day valid revenue (`Q02`) | 65.418 ms (`Seq Scan`) | 14.206 ms (`Index Only Scan`) | **78.3% faster** |
| Open stock alerts (`Q06`) | 2.802 ms (`Seq Scan`) | 0.417 ms (`Partial Index`) | **85.1% faster** |
| Monthly revenue summary (`Q07`) | 738.112 ms (Live View) | 1.733 ms (Materialized View) | **99.8% faster** |
| Customer RFM segmentation (`Q08`) | 195.055 ms (Live View) | 10.526 ms (Materialized View) | **94.6% faster** |
| Correlated subquery rewrite (`Q10`) | 229.312 ms (130,147 buffers) | 95.887 ms (903 buffers) | **58.2% faster / 99.3% fewer buffers** |

Full benchmark methodology, raw plans, and analysis of cases where indexes do not improve performance (e.g., 2,000-row catalog `Seq Scan` vs GIN): [optimization/benchmark_results.md](optimization/benchmark_results.md).

---

## Test Results (All 7 Suites Passing)

- `tests/schema_tests.sql` — PASS (4 schemas, 20 tables, partitioned `fact_order_events`, PKs)
- `tests/data_integrity_tests.sql` — PASS (row counts, non-negative inventory, order-to-item total reconciliation, return quantity bounds)
- `tests/function_tests.sql` — PASS (all 10 stored functions + `no_data_found` handling)
- `tests/procedure_tests.sql` — PASS (atomic order creation, idempotent payment replay, return caps, restock, transfer)
- `tests/trigger_tests.sql` — PASS (price audit JSONB log, stock alert open/auto-resolve, negative stock block)
- `tests/analytics_tests.sql` — PASS (executive KPIs & materialized view consistency)
- `tests/security_tests.sql` — PASS (`retail_readonly`, `retail_analyst` PII block, `inventory_manager` RLS shipping-only policy)

---

## Limitations & Future Improvements

- **Static Synthetic Seed**: Synthetic data uses deterministic distributions (`setseed(0.42)`) rather than live POS/webhook streams.
- **Partition Automation**: Quarterly partitions (`2024_q1`–`2026_q4`) are pre-created; production deployments should schedule `pg_partman` or a quarterly cron job for future years.
- **No Application Frontend**: Intentionally SQL-only; BI tools (Metabase, Superset, Power BI, pgAdmin) can connect directly to the `analytics` and `security` schemas.

---

## License

Licensed under the [MIT License](LICENSE).
