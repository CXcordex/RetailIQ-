# RetailIQ Performance Benchmark Results

All benchmarks were executed against the live **`large` dataset profile** on PostgreSQL 18.3 (`10,000` customers, `2,000` products, `100,000` orders, `299,778` order items, `20,000` inventory rows, `2,400` stock alerts) using `EXPLAIN (ANALYZE, BUFFERS)`.

Raw execution plans are preserved in:
- [baseline_plans.txt](file:///c:/Users/SAYAN%20ROY%20CHOWDHURY/OneDrive%20-%20INSTITUTE%20OF%20ENGINEERING%20&%20MANAGEMENT/Desktop/SQL%20project/optimization/execution_plans/baseline_plans.txt)
- [optimized_plans.txt](file:///c:/Users/SAYAN%20ROY%20CHOWDHURY/OneDrive - INSTITUTE OF ENGINEERING & MANAGEMENT/Desktop/SQL%20project/optimization/execution_plans/optimized_plans.txt)

## Summary Comparison Table

| ID | Query / Workload | Baseline Plan | Baseline Time (ms) | Baseline Buffers | Optimized Plan | Optimized Time (ms) | Optimized Buffers | Improvement |
| :--- | :--- | :--- | ---: | ---: | :--- | ---: | ---: | ---: |
| **Q01** | Customer order history (`customer_id = 42`) | `Seq Scan` on `orders` | 42.235 | 3,824 shared | `Index Only Scan` (`idx_orders_customer_date`) | 0.681 | 6 shared | **+98.4%** |
| **Q02** | 90-day valid orders revenue | `Seq Scan` on `orders` | 65.418 | 3,824 shared | `Index Only Scan` (`idx_orders_status_date_covering`) | 14.206 | 100 shared | **+78.3%** |
| **Q03** | 180-day product revenue join | `Parallel Seq Scan` | 164.191 | 7,525 shared | `Bitmap Index Scan` (`idx_orders_valid_date_partial`) | 138.801 | 5,760 shared | **+15.5%** |
| **Q04** | Product search (`smart \| wireless`) | `Seq Scan` (`ILIKE`) | 8.278 | 143 shared | `Seq Scan` (`tsvector @@`) | 1.482 | 143 shared | **+82.1%** |
| **Q05** | JSONB attribute filter | `Seq Scan` (`->>`) | 0.908 | 143 shared | `Seq Scan` (`@>`) | 0.990 | 143 shared | **-9.0% (see note)** |
| **Q06** | Open stock alerts (`warehouse_id = 1`) | `Seq Scan` on `stock_alerts` | 2.802 | 30 shared | `Bitmap Index Scan` (`idx_stock_alerts_open_partial`) | 0.417 | 32 shared | **+85.1%** |
| **Q07** | Monthly revenue summary (26 months) | Live View (`monthly_revenue_summary`) | 738.112 | 6,286 shared, 1,490 temp | Materialized View (`mv_monthly_revenue_summary`) | 1.733 | 1 shared | **+99.8%** |
| **Q08** | Customer RFM segmentation (10k) | Live View (`customer_rfm_segments`) | 195.055 | 4,013 shared | Materialized View (`mv_customer_rfm_segments`) | 10.526 | 150 shared | **+94.6%** |
| **Q09** | Single-month order aggregation | `Index Only Scan` on `orders` | 3.440 | 98 shared | `Seq Scan` on pruned `fact_order_events_2025_q4` | 6.584 | 156 shared | **Partition pruning verified** |
| **Q10** | Customers with >15 delivered orders | Correlated `SubPlan` (10k loops) | 229.312 | 130,147 shared | `Index Only Scan` + `HashAggregate` | 95.887 | 903 shared | **+58.2% (99.3% fewer buffers)** |

## Key Engineering Takeaways & When Indexes Do NOT Help

1. **Small Table / Low-Page-Count Threshold (Q04, Q05)**: `retail.products` has 2,000 rows occupying only **143 heap pages** (~1.1 MB). Even though GIN indexes (`idx_products_search_gin`, `idx_products_attributes_gin`) exist, PostgreSQL's cost-based optimizer intentionally chooses a `Seq Scan` over a GIN Bitmap Heap Scan because reading 143 contiguous cached pages is faster than random heap + GIN posting-list lookups. GIN indexes pay off once the catalog scales to 100k+ products.
2. **Materialized Views Eliminate Temp-Disk Spills (Q07)**: Live aggregation across 299,778 `order_items` spilled 1,490 temp blocks to disk (`738.112 ms`), whereas `mv_monthly_revenue_summary` served the exact same 26 monthly rows in **`1.733 ms`** from 1 buffer.
3. **Partition Pruning vs Covering Indexes (Q09)**: `analytics.fact_order_events` successfully pruned 11 of 12 quarterly partitions, scanning only `fact_order_events_2025_q4` (156 pages, `6.584 ms`). At 100k total rows, the covering index `idx_orders_status_date_covering` on `retail.orders` (`3.440 ms`) is still competitive; partitioning becomes dominant at 10M+ rows when B-tree depth and index maintenance overhead grow.
4. **Correlated Subquery Rewrite (Q10)**: Rewriting the correlated `SubPlan` (which executed 10,000 index-loop probes touching 130,147 buffers) into a single-pass `Index Only Scan` + `HashAggregate` cut buffer reads by **99.3%** (130,147 -> 903 buffers).
