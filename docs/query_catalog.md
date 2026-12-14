# RetailIQ Analytical Query Catalog (Q01–Q78)

All 78 queries are organized into 9 SQL modules under `analytics/`.

| Module | Queries | Focus Areas & Advanced SQL Features |
| :--- | :--- | :--- |
| `analytics/01_sales_analytics.sql` | Q01–Q18 | Total/monthly/yearly revenue, 7-day moving average (`ROWS BETWEEN`), MoM/YoY `LAG()`, gross profit, recursive CTE category tree, `ROLLUP`, `CUBE`, `GROUPING SETS`, Pareto 80/20, JSONB attributes, Full-Text `tsvector` search |
| `analytics/02_customer_analytics.sql` | Q19–Q30 | Active/new/returning customers, repeat purchase rate, churn buckets, `DENSE_RANK()`, `LAG()` inter-purchase intervals, `NTILE(4)`, `FIRST_VALUE()`/`LAST_VALUE()`, `INTERSECT`, `EXCEPT`, correlated subqueries, `FULL OUTER JOIN` |
| `analytics/03_inventory_analytics.sql` | Q31–Q42 | Available vs reserved stock, low-stock & out-of-stock, 90-day velocity, inventory turnover, days remaining, reorder recommendations, valuation, dead stock (`NOT EXISTS`), capacity utilization |
| `analytics/04_supplier_analytics.sql` | Q43–Q50 | Supplier ranking, `RIGHT JOIN` coverage, carrier transit days & on-time rate, regional delays, warehouse order-to-ship hours, `PERCENTILE_CONT(0.50/0.95)`, single-source risk |
| `analytics/05_payment_analytics.sql` | Q51–Q57 | Success/failure rates, method volume share, failure reasons, duplicate-attempt indicators, Z-score anomaly detection, rule-based fraud flags |
| `analytics/06_return_analytics.sql` | Q58–Q64 | Category/product return rates, monthly net revenue after refunds, return reasons, high-frequency returners, restock recovery rate |
| `analytics/07_cohort_analysis.sql` | Q65–Q69 | Monthly acquisition cohorts, M1–M6 retention matrix, cohort LTV, time-to-second-purchase, stored-function retention trend |
| `analytics/08_rfm_segmentation.sql` | Q70–Q74 | RFM segment distribution, Champions list, At-Risk win-back targets, tier-vs-RFM cross-tab, R×F monetary matrix |
| `analytics/09_executive_dashboard.sql` | Q75–Q78 | Single-row 13-KPI executive snapshot, 12-month trendline, top 5 profitable categories, operational risk monitor |
