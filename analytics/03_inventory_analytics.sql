-- ============================================================================
-- RetailIQ: 03_inventory_analytics.sql (Queries Q31 - Q42)
-- Purpose : Stock health, turnover, velocity, dead stock, and shortage forecast.
-- ============================================================================

-- Q31: Available vs Reserved Stock Across All Warehouses
SELECT
    w.warehouse_code,
    w.warehouse_name,
    SUM(i.quantity_on_hand) AS on_hand_units,
    SUM(i.quantity_reserved) AS reserved_units,
    SUM(i.quantity_on_hand - i.quantity_reserved) AS available_units
FROM retail.inventory i
JOIN retail.warehouses w ON w.warehouse_id = i.warehouse_id
GROUP BY w.warehouse_code, w.warehouse_name
ORDER BY available_units DESC;

-- Q32: Low-Stock Products Below Reorder Level
SELECT
    w.warehouse_code,
    p.sku,
    p.product_name,
    i.quantity_on_hand,
    i.quantity_reserved,
    (i.quantity_on_hand - i.quantity_reserved) AS available_units,
    i.reorder_level
FROM retail.inventory i
JOIN retail.warehouses w ON w.warehouse_id = i.warehouse_id
JOIN retail.products p ON p.product_id = i.product_id
WHERE (i.quantity_on_hand - i.quantity_reserved) BETWEEN 1 AND i.reorder_level
ORDER BY available_units ASC, p.sku
LIMIT 50;

-- Q33: Out-of-Stock Products by Warehouse
SELECT
    w.warehouse_code,
    w.region,
    COUNT(*) AS out_of_stock_skus
FROM retail.inventory i
JOIN retail.warehouses w ON w.warehouse_id = i.warehouse_id
WHERE (i.quantity_on_hand - i.quantity_reserved) = 0
GROUP BY w.warehouse_code, w.region
ORDER BY out_of_stock_skus DESC;

-- Q34: Fast-Moving vs Slow-Moving Inventory (90-Day Sales Velocity)
WITH velocity_90d AS (
    SELECT
        oi.product_id,
        SUM(oi.quantity) AS units_sold_90d
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
      AND o.order_date >= NOW() - INTERVAL '90 days'
    GROUP BY oi.product_id
),
stock_total AS (
    SELECT product_id, SUM(quantity_on_hand) AS total_stock
    FROM retail.inventory
    GROUP BY product_id
)
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    COALESCE(v.units_sold_90d, 0) AS units_sold_90d,
    COALESCE(st.total_stock, 0) AS total_stock,
    CASE
        WHEN COALESCE(v.units_sold_90d, 0) >= 30 THEN 'Fast-Moving'
        WHEN COALESCE(v.units_sold_90d, 0) >= 10 THEN 'Normal-Moving'
        WHEN COALESCE(v.units_sold_90d, 0) >= 1  THEN 'Slow-Moving'
        ELSE 'Dead Stock'
    END AS movement_class
FROM retail.products p
LEFT JOIN velocity_90d v ON v.product_id = p.product_id
LEFT JOIN stock_total st ON st.product_id = p.product_id
ORDER BY units_sold_90d DESC
LIMIT 40;

-- Q35: Inventory Turnover Ratio by Product Category (Last 365 Days)
WITH cat_cogs AS (
    SELECT p.category_id, SUM(oi.quantity * oi.unit_cost) AS cogs_365d
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    JOIN retail.products p ON p.product_id = oi.product_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
      AND o.order_date >= NOW() - INTERVAL '365 days'
    GROUP BY p.category_id
),
cat_inv AS (
    SELECT p.category_id, SUM(i.quantity_on_hand * p.unit_cost) AS current_inv_cost
    FROM retail.inventory i
    JOIN retail.products p ON p.product_id = i.product_id
    GROUP BY p.category_id
)
SELECT
    c.category_name,
    ROUND(COALESCE(cc.cogs_365d, 0.00), 2) AS cogs_365d,
    ROUND(COALESCE(ci.current_inv_cost, 0.00), 2) AS inventory_cost_value,
    ROUND(COALESCE(cc.cogs_365d, 0.00) / NULLIF(ci.current_inv_cost, 0), 4) AS inventory_turnover_ratio
FROM retail.categories c
LEFT JOIN cat_cogs cc ON cc.category_id = c.category_id
LEFT JOIN cat_inv ci ON ci.category_id = c.category_id
WHERE c.parent_category_id IS NOT NULL
ORDER BY inventory_turnover_ratio DESC NULLS LAST;

-- Q36: Days of Inventory Remaining & Estimated Future Stock Shortages
WITH vel_30d AS (
    SELECT
        o.warehouse_id,
        oi.product_id,
        SUM(oi.quantity)::numeric / 30.0 AS daily_velocity
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
      AND o.order_date >= NOW() - INTERVAL '30 days'
    GROUP BY o.warehouse_id, oi.product_id
)
SELECT
    w.warehouse_code,
    p.sku,
    (i.quantity_on_hand - i.quantity_reserved) AS available_units,
    ROUND(v.daily_velocity, 3) AS daily_sales_velocity,
    ROUND((i.quantity_on_hand - i.quantity_reserved) / NULLIF(v.daily_velocity, 0), 1) AS days_remaining
FROM retail.inventory i
JOIN vel_30d v ON v.warehouse_id = i.warehouse_id AND v.product_id = i.product_id
JOIN retail.warehouses w ON w.warehouse_id = i.warehouse_id
JOIN retail.products p ON p.product_id = i.product_id
WHERE v.daily_velocity > 0
  AND ((i.quantity_on_hand - i.quantity_reserved) / v.daily_velocity) < 14
ORDER BY days_remaining ASC
LIMIT 30;

-- Q37: Reorder Recommendations Using Stored Function
SELECT
    w.warehouse_code,
    p.sku,
    p.product_name,
    (i.quantity_on_hand - i.quantity_reserved) AS available_units,
    i.reorder_level,
    retail.calculate_reorder_quantity(i.warehouse_id, i.product_id, 7) AS recommended_order_qty
FROM retail.inventory i
JOIN retail.warehouses w ON w.warehouse_id = i.warehouse_id
JOIN retail.products p ON p.product_id = i.product_id
WHERE (i.quantity_on_hand - i.quantity_reserved) <= i.reorder_level
ORDER BY recommended_order_qty DESC
LIMIT 25;

-- Q38: Warehouse-Wise Inventory Valuation (Cost vs Retail)
SELECT
    w.warehouse_code,
    w.region,
    SUM(i.quantity_on_hand) AS total_units,
    ROUND(SUM(i.quantity_on_hand * p.unit_cost), 2) AS cost_valuation,
    ROUND(SUM(i.quantity_on_hand * p.unit_price), 2) AS retail_valuation,
    ROUND(SUM(i.quantity_on_hand * (p.unit_price - p.unit_cost)), 2) AS potential_gross_profit
FROM retail.inventory i
JOIN retail.warehouses w ON w.warehouse_id = i.warehouse_id
JOIN retail.products p ON p.product_id = i.product_id
GROUP BY w.warehouse_code, w.region
ORDER BY cost_valuation DESC;

-- Q39: Dead Stock Identification (Zero Sales in 180 Days Despite Positive Inventory)
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    SUM(i.quantity_on_hand) AS units_on_hand,
    ROUND(SUM(i.quantity_on_hand * p.unit_cost), 2) AS tied_up_capital
FROM retail.products p
JOIN retail.inventory i ON i.product_id = p.product_id
WHERE i.quantity_on_hand > 0
  AND NOT EXISTS (
      SELECT 1
      FROM retail.order_items oi
      JOIN retail.orders o ON o.order_id = oi.order_id
      WHERE oi.product_id = p.product_id
        AND o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
        AND o.order_date >= NOW() - INTERVAL '180 days'
  )
GROUP BY p.product_id, p.sku, p.product_name
ORDER BY tied_up_capital DESC
LIMIT 25;

-- Q40: Stock Movement History Summary by Movement Type
SELECT
    movement_type,
    COUNT(*) AS movement_events,
    SUM(ABS(quantity_change)) AS total_units_moved,
    MIN(created_at) AS earliest_event,
    MAX(created_at) AS latest_event
FROM retail.inventory_movements
GROUP BY movement_type
ORDER BY movement_events DESC;

-- Q41: Warehouse Capacity Utilization (CROSS JOIN + Inventory Aggregation)
WITH wh_units AS (
    SELECT warehouse_id, SUM(quantity_on_hand) AS current_units
    FROM retail.inventory
    GROUP BY warehouse_id
)
SELECT
    w.warehouse_code,
    w.capacity_units,
    COALESCE(wu.current_units, 0) AS current_units,
    ROUND(COALESCE(wu.current_units, 0)::numeric / w.capacity_units * 100.0, 2) AS utilization_pct
FROM retail.warehouses w
LEFT JOIN wh_units wu ON wu.warehouse_id = w.warehouse_id
ORDER BY utilization_pct DESC;

-- Q42: Open Stock Alerts Breakdown by Region and Alert Type
SELECT
    w.region,
    sa.alert_type,
    COUNT(*) AS open_alerts
FROM retail.stock_alerts sa
JOIN retail.warehouses w ON w.warehouse_id = sa.warehouse_id
WHERE sa.alert_status = 'open'
GROUP BY w.region, sa.alert_type
ORDER BY open_alerts DESC;
