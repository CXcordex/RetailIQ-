# RetailIQ Business Requirements & Metric Definitions

## 1. Business Problem

Mid-market and enterprise retail operations struggle with fragmented spreadsheets, oversold inventory during concurrent checkouts, inconsistent revenue reporting (double counting when joining orders to payments or order items), and slow ad-hoc analytical queries.

**RetailIQ** solves this by centralizing operational integrity and analytical intelligence inside PostgreSQL.

## 2. Authoritative Metric Definitions

| Metric | Authoritative Definition |
| :--- | :--- |
| **Recognized Gross Revenue** | `SUM(orders.total_amount)` where `order_status IN ('confirmed', 'processing', 'shipped', 'delivered')`. Excludes `pending` and `cancelled`. |
| **Net Revenue** | `Recognized Gross Revenue - SUM(returns.refund_amount)` where `return_status = 'refunded'`. |
| **Cost of Goods Sold (COGS)** | `SUM(order_items.quantity * order_items.unit_cost)` for valid orders (captured at purchase time). |
| **Gross Profit** | `SUM(order_items.quantity * (order_items.unit_price - order_items.unit_cost) - order_items.discount_amount)` for valid orders. |
| **Gross Margin (%)** | `(Gross Profit / Net Product Sales) * 100`. |
| **Average Order Value (AOV)** | `AVG(orders.total_amount)` across valid orders. |
| **Available Stock** | `inventory.quantity_on_hand - inventory.quantity_reserved`. |
| **Inventory Turnover** | `365-day COGS Sold / Current Inventory Cost Value`. |
| **Repeat Purchase Rate (%)** | `(Customers with >= 2 valid orders / Total purchasing customers) * 100`. |
| **On-Time Delivery Rate (%)** | `(Shipments with delivered_at <= promised_delivery_at / Total delivered shipments) * 100`. |
| **Return Rate (%)** | `(Units Returned / Units Sold) * 100` (product-level) or `(Returned Orders / Total Valid Orders) * 100` (order-level). |

## 3. Double-Counting Prevention Rules

1. **Order-to-OrderItems Joins**: Never aggregate `orders.total_amount` after joining `retail.order_items`; either aggregate `order_items` first in a CTE or sum `order_items.line_total` directly.
2. **Order-to-Payments Joins**: An order may have multiple `payments` rows (e.g., a failed retry followed by a completed charge). Always filter `payment_status = 'completed'` or aggregate `payments` in a CTE before joining to `orders`.
