# RetailIQ Performance Analysis Guide

This document explains the indexing, partitioning, and query optimization strategies implemented in RetailIQ. For exact measured timings on the 100,000-order dataset, see [benchmark_results.md](file:///c:/Users/SAYAN%20ROY%20CHOWDHURY/OneDrive%20-%20INSTITUTE%20OF%20ENGINEERING%20&%20MANAGEMENT/Desktop/SQL%20project/optimization/benchmark_results.md).

## 1. Indexing Strategy (`database/indexes/01_performance_indexes.sql`)

- **B-Tree Foreign Key Indexes**: Added on high-join FK columns (`orders.customer_id`, `orders.warehouse_id`, `order_items.product_id`, `payments.order_id`, `shipments.order_id`, `returns.order_id`) to eliminate sequential scans during joins and cascading checks.
- **Covering Indexes (`INCLUDE`)**: `idx_orders_status_date_covering` and `idx_order_items_order_covering` include frequently aggregated columns (`total_amount`, `quantity`, `line_total`, `unit_cost`) so PostgreSQL performs **Index-Only Scans** without touching heap pages.
- **Partial Indexes**: `idx_stock_alerts_open_partial` (`WHERE alert_status = 'open'`) and `idx_orders_valid_date_partial` index only active/relevant subsets, keeping index footprints small in shared buffers.
- **GIN Indexes**: `idx_products_search_gin` (`tsvector`) and `idx_products_attributes_gin` (`jsonb`) support multi-term full-text search and JSONB containment (`@>`).

## 2. Range Partitioning (`database/partitions/01_partitioned_order_facts.sql`)

`analytics.fact_order_events` is range-partitioned by `event_month` into quarterly child tables (`2024_q1` through `2026_q4` + `default`), with `event_month` included in the composite primary key `(event_id, event_month)` and unique constraint `(order_id, event_month)`.

## 3. Materialized View Refresh Strategy

- `analytics.sp_refresh_materialized_views()` refreshes all 4 MVs inside a procedure.
- Each MV has a `UNIQUE INDEX` (`uq_mv_monthly_rev_month`, `uq_mv_product_perf_id`, `uq_mv_customer_rfm_id`, `uq_mv_warehouse_stock_id`), enabling `REFRESH MATERIALIZED VIEW CONCURRENTLY` from `psql` or scheduled cron jobs without blocking concurrent BI readers.
