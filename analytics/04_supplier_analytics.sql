-- ============================================================================
-- RetailIQ: 04_supplier_analytics.sql (Queries Q43 - Q50)
-- Purpose : Supplier coverage, reliability ranking, carrier & fulfillment SLAs.
-- ============================================================================

-- Q43: Supplier Performance Ranking by Reliability and Primary Revenue
WITH sup_rev AS (
    SELECT
        ps.supplier_id,
        COUNT(DISTINCT ps.product_id) AS primary_skus,
        SUM(oi.quantity) AS units_sold,
        SUM(oi.line_total) AS revenue
    FROM retail.product_suppliers ps
    JOIN retail.order_items oi ON oi.product_id = ps.product_id
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE ps.is_primary = TRUE
      AND o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered')
    GROUP BY ps.supplier_id
)
SELECT
    s.supplier_code,
    s.supplier_name,
    s.country_code,
    s.reliability_score,
    s.lead_time_days,
    COALESCE(sr.primary_skus, 0) AS primary_skus,
    COALESCE(sr.units_sold, 0) AS units_sold,
    COALESCE(sr.revenue, 0.00) AS primary_revenue,
    RANK() OVER (ORDER BY COALESCE(sr.revenue, 0.00) DESC) AS revenue_rank
FROM retail.suppliers s
LEFT JOIN sup_rev sr ON sr.supplier_id = s.supplier_id
ORDER BY revenue_rank
LIMIT 25;

-- Q44: Supplier Product Coverage (Primary vs Backup Suppliers using RIGHT JOIN)
SELECT
    s.supplier_code,
    s.supplier_name,
    COUNT(ps.product_id) FILTER (WHERE ps.is_primary) AS primary_product_count,
    COUNT(ps.product_id) FILTER (WHERE NOT ps.is_primary) AS backup_product_count,
    ROUND(AVG(ps.supply_cost), 2) AS avg_supply_cost
FROM retail.product_suppliers ps
RIGHT JOIN retail.suppliers s ON s.supplier_id = ps.supplier_id
GROUP BY s.supplier_code, s.supplier_name
ORDER BY primary_product_count DESC, backup_product_count DESC
LIMIT 25;

-- Q45: Average Delivery Time (Days) and On-Time Delivery Rate by Carrier
SELECT
    carrier,
    COUNT(*) AS total_shipments,
    COUNT(*) FILTER (WHERE delivered_at IS NOT NULL) AS delivered_count,
    ROUND(AVG(EXTRACT(EPOCH FROM (delivered_at - shipped_at)) / 86400.0)
          FILTER (WHERE delivered_at IS NOT NULL AND shipped_at IS NOT NULL)::numeric, 2) AS avg_transit_days,
    COUNT(*) FILTER (WHERE delivered_at IS NOT NULL AND delivered_at > promised_delivery_at) AS delayed_count,
    ROUND(
        COUNT(*) FILTER (WHERE delivered_at IS NOT NULL AND delivered_at <= promised_delivery_at)::numeric
        / NULLIF(COUNT(*) FILTER (WHERE delivered_at IS NOT NULL), 0) * 100.0, 2
    ) AS on_time_delivery_pct
FROM retail.shipments
GROUP BY carrier
ORDER BY on_time_delivery_pct DESC;

-- Q46: Shipment Delay Percentage by Destination Region
SELECT
    ca.region,
    COUNT(*) AS delivered_shipments,
    COUNT(*) FILTER (WHERE s.delivered_at > s.promised_delivery_at) AS delayed_shipments,
    ROUND(
        COUNT(*) FILTER (WHERE s.delivered_at > s.promised_delivery_at)::numeric
        / NULLIF(COUNT(*), 0) * 100.0, 2
    ) AS delay_pct
FROM retail.shipments s
JOIN retail.orders o ON o.order_id = s.order_id
JOIN retail.customer_addresses ca ON ca.address_id = o.shipping_address_id
WHERE s.delivered_at IS NOT NULL
GROUP BY ca.region
ORDER BY delay_pct DESC;

-- Q47: Warehouse Fulfillment Performance (Order-to-Ship Hours & On-Time Rate)
SELECT
    w.warehouse_code,
    w.region,
    COUNT(s.shipment_id) AS total_shipments,
    ROUND(AVG(EXTRACT(EPOCH FROM (s.shipped_at - o.order_date)) / 3600.0)
          FILTER (WHERE s.shipped_at IS NOT NULL)::numeric, 2) AS avg_order_to_ship_hours,
    ROUND(
        COUNT(*) FILTER (WHERE s.delivered_at IS NOT NULL AND s.delivered_at <= s.promised_delivery_at)::numeric
        / NULLIF(COUNT(*) FILTER (WHERE s.delivered_at IS NOT NULL), 0) * 100.0, 2
    ) AS on_time_rate_pct
FROM retail.warehouses w
JOIN retail.shipments s ON s.warehouse_id = w.warehouse_id
JOIN retail.orders o ON o.order_id = s.order_id
GROUP BY w.warehouse_code, w.region
ORDER BY avg_order_to_ship_hours ASC;

-- Q48: Average Shipping Cost by Carrier and Shipment Status
SELECT
    carrier,
    shipment_status,
    COUNT(*) AS shipment_count,
    ROUND(AVG(shipping_cost), 2) AS avg_shipping_cost,
    SUM(shipping_cost) AS total_shipping_cost
FROM retail.shipments
GROUP BY carrier, shipment_status
ORDER BY carrier, shipment_count DESC;

-- Q49: End-to-End Order Fulfillment Time (Order Date to Delivery Date) Percentiles
SELECT
    w.region,
    COUNT(*) AS delivered_orders,
    ROUND(AVG(EXTRACT(EPOCH FROM (s.delivered_at - o.order_date)) / 86400.0)::numeric, 2) AS avg_fulfillment_days,
    PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (s.delivered_at - o.order_date)) / 86400.0)::numeric(10,2) AS p50_days,
    PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (s.delivered_at - o.order_date)) / 86400.0)::numeric(10,2) AS p95_days
FROM retail.shipments s
JOIN retail.orders o ON o.order_id = s.order_id
JOIN retail.warehouses w ON w.warehouse_id = s.warehouse_id
WHERE s.delivered_at IS NOT NULL
GROUP BY w.region
ORDER BY avg_fulfillment_days;

-- Q50: Single-Sourced Products (Supply Chain Concentration Risk)
SELECT
    p.product_id,
    p.sku,
    p.product_name,
    s.supplier_name,
    ps.lead_time_days
FROM retail.products p
JOIN retail.product_suppliers ps ON ps.product_id = p.product_id
JOIN retail.suppliers s ON s.supplier_id = ps.supplier_id
WHERE p.is_active = TRUE
  AND NOT EXISTS (
      SELECT 1 FROM retail.product_suppliers ps2
      WHERE ps2.product_id = p.product_id
        AND ps2.supplier_id <> ps.supplier_id
  )
ORDER BY ps.lead_time_days DESC, p.product_id
LIMIT 25;
