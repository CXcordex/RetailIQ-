-- ============================================================================
-- RetailIQ: 05_orders.sql
-- Purpose : Seed orders and order_items across 25 months of history.
--           Profile 'large' = 100,000 orders (~300,000 items);
--           Profile 'small' = 2,000 orders (~6,000 items).
-- ============================================================================

\if :{?dataset_profile}
\else
\set dataset_profile 'large'
\endif

\if :{?seed_val}
\else
\set seed_val 0.42
\endif

SELECT setseed(:seed_val);
SELECT set_config('retailiq.dataset_profile', :'dataset_profile', false);

DO $$
DECLARE
    v_profile       TEXT := COALESCE(NULLIF(current_setting('retailiq.dataset_profile', true), ''), 'large');
    v_order_count   INT  := CASE WHEN v_profile = 'small' THEN 2000 ELSE 100000 END;
    v_cust_count    INT;
    v_prod_count    INT;
    v_wh_count      INT;
    v_existing      INT;
BEGIN
    SELECT COUNT(*) INTO v_existing FROM retail.orders;
    IF v_existing >= v_order_count THEN
        RAISE NOTICE 'Orders already seeded (% rows). Skipping.', v_existing;
        RETURN;
    END IF;

    SELECT COUNT(*) INTO v_cust_count FROM retail.customers;
    SELECT COUNT(*) INTO v_prod_count FROM retail.products;
    SELECT COUNT(*) INTO v_wh_count   FROM retail.warehouses;

    -- 1. Insert order headers with power-law customer distribution & seasonal date skew
    WITH cust_map AS (
        SELECT c.customer_id,
               ca.address_id,
               ROW_NUMBER() OVER (ORDER BY c.customer_id) AS rn
        FROM retail.customers c
        LEFT JOIN LATERAL (
            SELECT address_id FROM retail.customer_addresses
            WHERE customer_id = c.customer_id AND is_default = TRUE
            LIMIT 1
        ) ca ON TRUE
    ),
    wh_map AS (
        SELECT warehouse_id, ROW_NUMBER() OVER (ORDER BY warehouse_id) AS rn
        FROM retail.warehouses
    ),
    order_raw AS (
        SELECT
            gs,
            NOW() - (POWER(random(), 0.92) * INTERVAL '750 days') AS ord_ts,
            random() AS r_stat,
            random() AS r_ship
        FROM generate_series(1, v_order_count) AS gs
    ),
    order_gen AS (
        SELECT
            gs,
            'ORD-' || TO_CHAR(ord_ts, 'YYYYMM') || '-' || LPAD(gs::text, 7, '0') AS order_number,
            1 + FLOOR(POWER(random(), 1.65) * v_cust_count)::int AS cust_rn,
            1 + FLOOR(random() * v_wh_count)::int AS wh_rn,
            ord_ts,
            CASE
                WHEN r_stat < 0.76 THEN 'delivered'
                WHEN r_stat < 0.82 THEN 'shipped'
                WHEN r_stat < 0.86 THEN 'processing'
                WHEN r_stat < 0.89 THEN 'confirmed'
                WHEN r_stat < 0.91 THEN 'pending'
                WHEN r_stat < 0.96 THEN 'cancelled'
                ELSE 'refunded'
            END AS order_status,
            CASE WHEN r_ship < 0.35 THEN 0.00 ELSE ROUND((5.99 + random() * 14.00)::numeric, 2) END AS shipping_cost
        FROM order_raw
    )
    INSERT INTO retail.orders (
        order_number, customer_id, shipping_address_id, warehouse_id,
        order_status, order_date, shipping_cost, created_at, updated_at
    )
    SELECT
        og.order_number,
        cm.customer_id,
        cm.address_id,
        wm.warehouse_id,
        og.order_status,
        og.ord_ts,
        og.shipping_cost,
        og.ord_ts,
        og.ord_ts
    FROM order_gen og
    JOIN cust_map cm ON cm.rn = LEAST(og.cust_rn, v_cust_count)
    JOIN wh_map wm   ON wm.rn = LEAST(og.wh_rn, v_wh_count)
    ON CONFLICT (order_number) DO NOTHING;

    -- 2. Insert 1 to 5 items per order (average ~3.0 items/order => ~300,000 items for 100k orders)
    WITH prod_map AS (
        SELECT product_id, unit_price, unit_cost, tax_rate,
               ROW_NUMBER() OVER (ORDER BY product_id) AS rn
        FROM retail.products
    ),
    order_item_plan AS (
        SELECT
            o.order_id,
            o.order_date,
            1 + FLOOR(random() * 5)::int AS item_count,
            1 + FLOOR(random() * v_prod_count)::int AS base_prod_rn
        FROM retail.orders o
        WHERE NOT EXISTS (SELECT 1 FROM retail.order_items oi WHERE oi.order_id = o.order_id)
    ),
    expanded_items AS (
        SELECT
            oip.order_id,
            oip.order_date,
            1 + ((oip.base_prod_rn + (idx * 37) - 1) % v_prod_count) AS prod_rn,
            1 + FLOOR(POWER(random(), 1.9) * 4)::int AS qty,
            CASE WHEN random() < 0.28 THEN ROUND((0.05 + random() * 0.20)::numeric, 4) ELSE 0.0000 END AS disc_pct
        FROM order_item_plan oip
        CROSS JOIN LATERAL generate_series(1, oip.item_count) AS idx
    )
    INSERT INTO retail.order_items (
        order_id, product_id, quantity, unit_price, unit_cost,
        discount_amount, tax_amount, line_total, created_at
    )
    SELECT
        ei.order_id,
        pm.product_id,
        ei.qty,
        pm.unit_price,
        pm.unit_cost,
        ROUND((pm.unit_price * ei.qty * ei.disc_pct)::numeric, 2) AS disc_amt,
        ROUND(((pm.unit_price * ei.qty * (1 - ei.disc_pct)) * pm.tax_rate)::numeric, 2) AS tax_amt,
        ROUND(((pm.unit_price * ei.qty * (1 - ei.disc_pct)) * (1 + pm.tax_rate))::numeric, 2) AS line_tot,
        ei.order_date
    FROM expanded_items ei
    JOIN prod_map pm ON pm.rn = ei.prod_rn
    ON CONFLICT (order_id, product_id) DO NOTHING;

    -- 3. Reconcile order header financial totals from order_items
    WITH item_totals AS (
        SELECT
            order_id,
            SUM(unit_price * quantity) AS sum_subtotal,
            SUM(discount_amount)       AS sum_discount,
            SUM(tax_amount)            AS sum_tax
        FROM retail.order_items
        GROUP BY order_id
    )
    UPDATE retail.orders o
    SET
        subtotal_amount = it.sum_subtotal,
        discount_amount = it.sum_discount,
        tax_amount      = it.sum_tax,
        total_amount    = ROUND((it.sum_subtotal - it.sum_discount + it.sum_tax + o.shipping_cost)::numeric, 2)
    FROM item_totals it
    WHERE o.order_id = it.order_id
      AND o.total_amount = 0.00;

    RAISE NOTICE 'Seeded % orders and reconciled order_items totals.', v_order_count;
END $$;
