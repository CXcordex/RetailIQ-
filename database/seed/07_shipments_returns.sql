-- ============================================================================
-- RetailIQ: 07_shipments_returns.sql
-- Purpose : Seed shipments, returns, return_items, product reviews, and initial stock alerts.
-- ============================================================================

\if :{?seed_val}
\else
\set seed_val 0.42
\endif

SELECT setseed(:seed_val);

ANALYZE retail.orders;
ANALYZE retail.order_items;

DO $$
DECLARE
    v_existing INT;
BEGIN
    SELECT COUNT(*) INTO v_existing FROM retail.shipments;
    IF v_existing > 0 THEN
        RAISE NOTICE 'Shipments already seeded (% rows). Skipping.', v_existing;
        RETURN;
    END IF;

    -- 1. Shipments for confirmed/processing/shipped/delivered/refunded orders
    INSERT INTO retail.shipments (
        order_id, warehouse_id, carrier, tracking_number, shipment_status,
        shipping_cost, shipped_at, promised_delivery_at, delivered_at,
        created_at, updated_at
    )
    SELECT
        o.order_id,
        o.warehouse_id,
        (ARRAY['FedEx', 'UPS', 'USPS', 'DHL', 'OnTrac'])[1 + (o.order_id % 5)],
        'TRK-' || LPAD(o.order_id::text, 10, '0'),
        CASE
            WHEN o.order_status = 'delivered' THEN 'delivered'
            WHEN o.order_status = 'refunded'  THEN 'returned'
            WHEN o.order_status = 'shipped'   THEN CASE WHEN (o.order_id % 8 = 0) THEN 'delayed' ELSE 'in_transit' END
            ELSE 'preparing'
        END,
        CASE WHEN o.shipping_cost > 0 THEN o.shipping_cost ELSE ROUND((4.50 + random() * 8.00)::numeric, 2) END,
        CASE WHEN o.order_status IN ('shipped', 'delivered', 'refunded')
             THEN o.order_date + ((6 + (o.order_id % 36)) * INTERVAL '1 hour')
             ELSE NULL END,
        o.order_date + INTERVAL '5 days',
        CASE WHEN o.order_status IN ('delivered', 'refunded')
             THEN o.order_date + ((2 + (o.order_id % 6)) * INTERVAL '1 day') +
                  CASE WHEN (o.order_id % 9 = 0) THEN INTERVAL '3 days' ELSE INTERVAL '0 days' END
             ELSE NULL END,
        o.order_date,
        o.order_date
    FROM retail.orders o
    WHERE o.order_status IN ('confirmed', 'processing', 'shipped', 'delivered', 'refunded');

    -- 2. Returns for 'refunded' orders + ~2.5% partial returns on 'delivered' orders
    INSERT INTO retail.returns (
        order_id, customer_id, return_status, return_reason,
        refund_amount, requested_at, processed_at, notes, created_at, updated_at
    )
    SELECT
        o.order_id,
        o.customer_id,
        CASE WHEN o.order_status = 'refunded' THEN 'refunded'
             WHEN o.order_id % 5 = 0 THEN 'approved'
             ELSE 'refunded' END,
        (ARRAY['defective', 'wrong_item', 'not_as_described', 'changed_mind', 'damaged_in_transit', 'late_delivery'])[1 + (o.order_id % 6)],
        0.00,
        o.order_date + INTERVAL '8 days',
        o.order_date + INTERVAL '11 days',
        'Automated historical return record',
        o.order_date + INTERVAL '8 days',
        o.order_date + INTERVAL '11 days'
    FROM retail.orders o
    WHERE o.order_status = 'refunded'
       OR (o.order_status = 'delivered' AND (o.order_id % 40) = 0);

    -- 3. Return Items: full return for 'refunded' orders, first item for partial returns
    INSERT INTO retail.return_items (
        return_id, order_item_id, quantity_returned, refund_amount, condition_status, restocked, created_at
    )
    SELECT
        r.return_id,
        oi.order_item_id,
        CASE WHEN o.order_status = 'refunded' THEN oi.quantity ELSE 1 END,
        CASE WHEN o.order_status = 'refunded' THEN oi.line_total
             ELSE ROUND((oi.line_total / oi.quantity)::numeric, 2) END,
        (ARRAY['unopened', 'opened_good', 'damaged', 'defective'])[1 + (oi.order_item_id % 4)],
        (oi.order_item_id % 2 = 0),
        r.requested_at
    FROM retail.returns r
    JOIN retail.orders o ON o.order_id = r.order_id
    JOIN LATERAL (
        SELECT order_item_id, quantity, line_total
        FROM retail.order_items
        WHERE order_id = r.order_id
        ORDER BY product_id
        LIMIT CASE WHEN o.order_status = 'refunded' THEN 10 ELSE 1 END
    ) oi ON TRUE;

    -- Reconcile returns.refund_amount from return_items
    UPDATE retail.returns r
    SET refund_amount = sub.total_refund
    FROM (
        SELECT return_id, SUM(refund_amount) AS total_refund
        FROM retail.return_items
        GROUP BY return_id
    ) sub
    WHERE r.return_id = sub.return_id;

    -- 4. Verified-purchase product reviews (~25% of delivered orders, 1st item)
    INSERT INTO retail.reviews (
        product_id, customer_id, order_id, rating, review_title, review_body,
        is_verified_purchase, created_at, updated_at
    )
    SELECT
        oi.product_id,
        o.customer_id,
        o.order_id,
        CASE
            WHEN r_rat < 0.45 THEN 5
            WHEN r_rat < 0.78 THEN 4
            WHEN r_rat < 0.90 THEN 3
            WHEN r_rat < 0.96 THEN 2
            ELSE 1
        END,
        (ARRAY['Great quality!', 'Solid value', 'Works as expected', 'Fast delivery', 'Could be better', 'Exceeded expectations'])[1 + (o.order_id % 6)],
        'Verified customer review for order ' || o.order_number || '.',
        TRUE,
        o.order_date + INTERVAL '10 days',
        o.order_date + INTERVAL '10 days'
    FROM retail.orders o
    JOIN LATERAL (
        SELECT product_id FROM retail.order_items WHERE order_id = o.order_id ORDER BY product_id LIMIT 1
    ) oi ON TRUE
    CROSS JOIN LATERAL (SELECT (o.order_id * 0) + random() AS r_rat) rnd
    WHERE o.order_status = 'delivered'
      AND (o.order_id % 4) = 0
    ON CONFLICT (product_id, customer_id, order_id) DO NOTHING;

    -- 5. Initial stock_alerts for low/out-of-stock inventory
    INSERT INTO retail.stock_alerts (
        warehouse_id, product_id, alert_type, current_available, reorder_level, alert_status
    )
    SELECT
        i.warehouse_id,
        i.product_id,
        CASE WHEN (i.quantity_on_hand - i.quantity_reserved) = 0 THEN 'out_of_stock' ELSE 'low_stock' END,
        (i.quantity_on_hand - i.quantity_reserved),
        i.reorder_level,
        'open'
    FROM retail.inventory i
    WHERE (i.quantity_on_hand - i.quantity_reserved) <= i.reorder_level;

    RAISE NOTICE 'Seeded shipments, returns, return_items, reviews, and initial stock alerts.';
END $$;
