# RetailIQ Technical Interview Questions & Answers (50+)

## Schema Design & Normalization

**1. Why is `retail.products` normalized to 3NF while `retail.orders` stores `subtotal_amount` and `total_amount`?**
`orders` totals are an intentional, documented denormalization maintained atomically by `sp_create_order`. Storing header totals avoids scanning 300k+ `order_items` rows for every order-level financial query, while `order_items` snapshots `unit_price` and `unit_cost` at purchase time so historical margins remain accurate if catalog prices change.

**2. Why use `NUMERIC(12, 2)` instead of `FLOAT` or `DOUBLE PRECISION` for money?**
Binary floating-point types (`FLOAT`/`REAL`) introduce rounding artifacts in base-10 arithmetic (e.g. `0.1 + 0.2 != 0.3`). `NUMERIC(12, 2)` stores exact decimal digits, guaranteeing penny-accurate financial reconciliation.

**3. How are composite primary keys used in RetailIQ?**
`retail.product_suppliers` uses `(product_id, supplier_id)` and `retail.product_discounts` uses `(product_id, discount_id)` as natural composite primary keys, preventing duplicate mappings without an extra surrogate column. `analytics.fact_order_events` uses `(event_id, event_month)` because PostgreSQL requires partition keys in all primary/unique constraints on partitioned tables.

**4. Why use `GENERATED ALWAYS AS IDENTITY` instead of `SERIAL`?**
`IDENTITY` is SQL-standard, prevents accidental manual sequence desynchronization unless `OVERRIDING SYSTEM VALUE` is specified, and avoids permission quirks around standalone `SERIAL` sequences.

**5. Why choose `ON DELETE RESTRICT` on `order_items.product_id` and `orders.customer_id`?**
Financial and order history must never be silently destroyed when a product or customer is retired. Soft-deactivation (`is_active = FALSE`) is used instead of hard deletes.

**6. How does `retail.categories` model multi-level taxonomies?**
Using a self-referencing foreign key `parent_category_id REFERENCES retail.categories(category_id)` and queried via a `WITH RECURSIVE` CTE (`Q08`).

**7. Why separate schemas (`retail`, `analytics`, `security`, `audit`)?**
Schema separation enforces clean ownership boundaries, simplifies RBAC (`GRANT USAGE ON SCHEMA analytics TO retail_analyst`), isolates PII masking views, and keeps audit logs tamper-evident.

**8. How is `search_vector` maintained on `retail.products` without a trigger?**
It uses a PostgreSQL `GENERATED ALWAYS AS (to_tsvector('english', ...)) STORED` column, automatically staying in sync on `INSERT` and `UPDATE` with zero trigger overhead.

**9. What is the difference between `quantity_on_hand`, `quantity_reserved`, and available stock?**
`quantity_on_hand` is physical stock in the warehouse; `quantity_reserved` is stock allocated to `pending` orders; available stock is `quantity_on_hand - quantity_reserved`, enforced non-negative via `CHECK (quantity_reserved <= quantity_on_hand)`.

**10. How does `retail.payments` prevent duplicate charges from network retries?**
Via a `UNIQUE` constraint on `idempotency_key` combined with an early lookup in `sp_process_payment` that returns the existing `payment_id` on replay.

---

## Transactions, Concurrency & ACID

**11. How does `sp_create_order` prevent overselling under concurrent checkouts?**
It locks each `retail.inventory` row with `SELECT ... FOR UPDATE` before checking `(quantity_on_hand - quantity_reserved) >= p_quantity`. Concurrent transactions block on the row lock until the first commits or rolls back.

**12. How does RetailIQ prevent deadlocks when an order or transfer touches multiple rows?**
Both `sp_create_order` (orders items by `product_id ASC`) and `sp_transfer_stock` (locks `LEAST(from_wh, to_wh)` before `GREATEST(from_wh, to_wh)`) enforce deterministic lock acquisition order.

**13. Explain the inventory ownership lifecycle across procedures.**
`sp_create_order` increments `quantity_reserved`; `sp_process_payment` decrements both `quantity_on_hand` and `quantity_reserved`; `sp_cancel_order` releases `quantity_reserved` (if `pending`) or restocks `quantity_on_hand` (if `confirmed`); `sp_process_return` restocks good-condition items.

**14. Why can't `REFRESH MATERIALIZED VIEW CONCURRENTLY` run inside a PL/pgSQL procedure?**
PostgreSQL forbids `CONCURRENTLY` refreshes inside an explicit transaction block, and `CALL procedure()` runs inside a transaction context. Concurrent refreshes must be executed as standalone statements outside transactions.

**15. What happens when a `SAVEPOINT` is rolled back in `transactions/rollback_demo.sql`?**
`ROLLBACK TO SAVEPOINT` undoes only the failed inner operation while preserving the outer transaction state, allowing recovery without aborting the entire unit of work.

**16. When would you use `SERIALIZABLE` vs `READ COMMITTED` in RetailIQ?**
`READ COMMITTED` + `SELECT ... FOR UPDATE` is ideal for high-throughput order placement because it avoids serialization retry storms on unrelated rows. `SERIALIZABLE` is useful for strict multi-table financial reconciliation batches where phantom reads cannot be tolerated.

**17. How are circular trigger dependencies avoided?**
Triggers only validate invariants (`fn_validate_inventory_update`), maintain `updated_at`, log to `audit.audit_logs`, or manage `stock_alerts`. Triggers never `UPDATE` `retail.inventory` or `retail.orders` recursively.

**18. Why use `SECURITY DEFINER` on audit trigger functions?**
So operational roles (`inventory_manager`, `finance_manager`) can trigger inserts into `audit.audit_logs` without needing direct `INSERT` or `UPDATE` privileges on the `audit` schema.

**19. How does `fn_validate_order_transition` enforce state-machine integrity?**
A `BEFORE UPDATE OF order_status` trigger blocks transitions out of terminal states (`cancelled`, `refunded`) and restricts `delivered` orders to transition only to `refunded`.

**20. How are refund totals capped so refunds never exceed paid amounts?**
`sp_process_return` sums prior non-rejected `return_items` quantities and prior `refunded` amounts on the order, rejecting any return exceeding purchased quantity or paid total.

---

## Advanced SQL & Analytics

**21. How do you avoid double counting revenue when joining `orders` to `order_items` or `payments`?**
Never sum `orders.total_amount` after joining 1:N child tables. Either aggregate `order_items` / `payments` in a CTE first, or sum `order_items.line_total` directly.

**22. Explain the difference between `ROW_NUMBER()`, `RANK()`, and `DENSE_RANK()`.**
`ROW_NUMBER()` assigns unique sequential integers; `RANK()` assigns identical ranks to ties and leaves gaps (`1, 1, 3`); `DENSE_RANK()` assigns identical ranks without gaps (`1, 1, 2`).

**23. Why specify `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING` with `LAST_VALUE()`?**
PostgreSQL's default window frame when `ORDER BY` is present is `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`, which makes `LAST_VALUE()` return the current row's value unless the frame is extended to `UNBOUNDED FOLLOWING`.

**24. How does `FILTER (WHERE ...)` improve conditional aggregation over `CASE WHEN`?**
`COUNT(*) FILTER (WHERE order_status = 'delivered')` is cleaner, more readable, and signals intent directly to the PostgreSQL planner for aggregates.

**25. How does the 7-day moving average in `Q04` work?**
`AVG(daily_revenue) OVER (ORDER BY sales_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)` computes the rolling mean over the current day and the 6 preceding rows.

**26. What is the difference between `ROLLUP`, `CUBE`, and `GROUPING SETS`?**
`ROLLUP(a, b)` generates `(a, b)`, `(a)`, `()`; `CUBE(a, b)` generates all $2^n$ combinations `(a, b)`, `(a)`, `(b)`, `()`; `GROUPING SETS` lets you specify exact combinations like `((a), (b), ())`.

**27. How does `Q66` build the monthly cohort retention matrix?**
It computes each customer's `cohort_month` via `MIN(order_date)`, calculates `month_offset` in months using `age()`, and pivots offsets 1–6 using conditional `COUNT(*) FILTER (WHERE month_offset = N)`.

**28. How does RFM segmentation (`analytics.customer_rfm_segments`) score customers?**
Using `NTILE(5)` over `recency_days DESC`, `frequency ASC`, and `monetary ASC` to bucket customers into quintiles 1–5 and map them to segments like `Champions` and `At Risk`.

**29. How does `Q14` implement Pareto (80/20) revenue analysis?**
It computes cumulative revenue sorted descending via `SUM(revenue) OVER (ORDER BY revenue DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)` and divides by `SUM(revenue) OVER ()`.

**30. How does `Q55` detect unusually large payments?**
It computes population mean and standard deviation (`STDDEV_POP`) and flags payments with Z-score > 3 (`amount > mean + 3 * stddev`).

---

## Performance Optimization & Indexing

**31. When does a covering index (`INCLUDE`) enable an Index-Only Scan?**
When all columns referenced in `SELECT`, `WHERE`, and `JOIN` are present in the index key or `INCLUDE` payload, and the table's visibility map pages are marked all-visible (after `VACUUM`/`ANALYZE`).

**32. Why use a partial index like `idx_stock_alerts_open_partial`?**
Most `stock_alerts` eventually become `'resolved'`. Indexing `WHERE alert_status = 'open'` keeps the index tiny, in memory, and fast for operational dashboards.

**33. Why use a GIN index for `products.attributes` and `products.search_vector`?**
B-tree indexes cannot accelerate JSONB containment (`@>`) or `tsvector` (`@@`) queries. GIN (Generalized Inverted Index) indexes individual keys/lexemes for fast multi-term lookups.

**34. Why did `Q05` rewrite `attributes->>'edition' = 'limited'` to `attributes @> '{"edition": "limited"}'`?**
The `->>` operator extracts text and cannot use a standard JSONB GIN index, whereas the `@>` containment operator directly leverages `idx_products_attributes_gin`.

**35. How does table partitioning improve `analytics.fact_order_events`?**
Querying `WHERE event_month = DATE '2025-11-01'` allows the planner to perform **partition pruning**, scanning only `fact_order_events_2025_q4` and skipping all other partitions.

**36. When do indexes NOT improve performance?**
1) Very small tables (e.g., 10 warehouses, 30 categories) where a Sequential Scan is faster than random index I/O; 2) Low-selectivity predicates returning >15–20% of rows; 3) Unindexed expressions (`ILIKE '%term%'` without trigram GIN, or `EXTRACT(YEAR FROM col)` on an unindexed expression).

**37. What is the difference between `EXPLAIN` and `EXPLAIN (ANALYZE, BUFFERS)`?**
`EXPLAIN` shows only estimated costs and planned nodes. `EXPLAIN (ANALYZE, BUFFERS)` actually executes the query and reports real wall-clock planning/execution time, actual row counts, and shared buffer hits/reads.

**38. Why run `ANALYZE` after bulk seeding?**
`ANALYZE` updates `pg_statistic` histograms and most-common-value lists so the cost-based optimizer chooses accurate join strategies and index scans.

**39. Why load bulk seed data before creating secondary indexes?**
Inserting 300k+ rows into an unindexed table and then building B-tree/GIN indexes via `CREATE INDEX` uses bulk sorting, which is significantly faster and produces less index bloat than row-by-row index updates.

**40. Why rewrite correlated subqueries (`Q10`/`B10`) into `GROUP BY` + `HAVING`?**
Correlated subqueries can force nested-loop re-evaluation per outer row, whereas `JOIN ... GROUP BY ... HAVING` allows hash aggregation in a single pass.

---

## Security, DevOps & Operations

**41. How does RetailIQ prevent PII leakage to analysts?**
`retail_analyst` has column-level `SELECT` excluding `email`, `phone`, and `date_of_birth` on `retail.customers`, and queries `security.v_customers_masked` instead.

**42. How does Row-Level Security (RLS) protect `retail.customer_addresses`?**
`inventory_manager` has an RLS `SELECT` policy restricting rows to `address_type = 'shipping'`, while `finance_manager` and `retail_admin` can view both billing and shipping addresses.

**43. Why bind Docker ports to `127.0.0.1:5432:5432` instead of `5432:5432`?**
Binding to `127.0.0.1` prevents Docker from exposing PostgreSQL or pgAdmin on `0.0.0.0` (all network interfaces / public LAN).

**44. How does PostgreSQL Docker initialization behave on subsequent restarts?**
`/docker-entrypoint-initdb.d` scripts run **only** when `PGDATA` (`retailiq_pg_data` volume) is empty. Restarts preserve data; incremental changes use `database/migrations/`.

**45. How do you verify `REFRESH MATERIALIZED VIEW` has unique index support?**
Every MV in `database/materialized_views/01_materialized_views.sql` has a `CREATE UNIQUE INDEX` (`uq_mv_monthly_rev_month`, `uq_mv_product_perf_id`, `uq_mv_customer_rfm_id`, `uq_mv_warehouse_stock_id`), which is mandatory for `CONCURRENTLY`.

**46. What happens if `retail_readonly` attempts `INSERT` or `SELECT` on `retail.payments`?**
PostgreSQL raises `ERROR: permission denied for table payments` (`insufficient_privilege`), verified in `tests/security_tests.sql`.

**47. Why use `setseed(0.42)` in seed scripts?**
`setseed()` initializes PostgreSQL's PRNG so synthetic data distributions remain reproducible across runs.

**48. What limits apply when deploying RetailIQ to Neon or Supabase free tiers?**
Storage caps (~500 MB) require using `DATASET_PROFILE=small`, and managed providers restrict cluster-wide `SUPERUSER`/`CREATEROLE` statements.

**49. How does `retail.schema_migrations` support non-destructive upgrades?**
It records applied migration version IDs (`V001`, etc.) and timestamps so incremental `ALTER` scripts are tracked without wiping the Docker volume.

**50. How is revenue reconciliation verified in the test suite?**
`tests/data_integrity_tests.sql` checks that `orders.total_amount` matches `SUM(order_items.line_total) + orders.shipping_cost` within \$0.05 across all 100,000 orders, and `tests/analytics_tests.sql` verifies `mv_monthly_revenue_summary` matches `monthly_revenue_summary`.
