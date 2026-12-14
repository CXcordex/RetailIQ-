-- ============================================================================
-- RetailIQ: 06_payments.sql
-- Purpose : Seed payment records matching order totals and statuses,
--           including realistic failed payment attempts prior to success.
-- ============================================================================

\if :{?seed_val}
\else
\set seed_val 0.42
\endif

SELECT setseed(:seed_val);

DO $$
DECLARE
    v_existing INT;
BEGIN
    SELECT COUNT(*) INTO v_existing FROM retail.payments;
    IF v_existing > 0 THEN
        RAISE NOTICE 'Payments already seeded (% rows). Skipping.', v_existing;
        RETURN;
    END IF;

    -- Primary payment record per order
    INSERT INTO retail.payments (
        order_id, idempotency_key, payment_method, payment_status,
        amount, currency_code, transaction_ref, paid_at, failure_reason,
        created_at, updated_at
    )
    SELECT
        o.order_id,
        'IDEMP-' || o.order_id || '-1',
        CASE
            WHEN r_m < 0.42 THEN 'credit_card'
            WHEN r_m < 0.64 THEN 'debit_card'
            WHEN r_m < 0.80 THEN 'upi'
            WHEN r_m < 0.90 THEN 'wallet'
            WHEN r_m < 0.96 THEN 'net_banking'
            ELSE 'cod'
        END,
        CASE
            WHEN o.order_status IN ('delivered', 'shipped', 'processing', 'confirmed') THEN 'completed'
            WHEN o.order_status = 'refunded' THEN 'refunded'
            WHEN o.order_status = 'cancelled' THEN 'failed'
            ELSE 'pending'
        END,
        GREATEST(o.total_amount, 1.00),
        o.currency_code,
        'TXN-' || LPAD(o.order_id::text, 9, '0') || '-1',
        CASE
            WHEN o.order_status IN ('delivered', 'shipped', 'processing', 'confirmed', 'refunded')
                THEN o.order_date + INTERVAL '2 minutes'
            ELSE NULL
        END,
        CASE
            WHEN o.order_status = 'cancelled' THEN 'Order cancelled / authorization voided'
            ELSE NULL
        END,
        o.order_date + INTERVAL '1 minute',
        o.order_date + INTERVAL '2 minutes'
    FROM (
        SELECT *, random() AS r_m
        FROM retail.orders
    ) o;

    -- Add ~3% prior failed payment attempts on completed orders (for payment failure analytics)
    INSERT INTO retail.payments (
        order_id, idempotency_key, payment_method, payment_status,
        amount, currency_code, transaction_ref, paid_at, failure_reason,
        created_at, updated_at
    )
    SELECT
        o.order_id,
        'IDEMP-' || o.order_id || '-RETRY0',
        'credit_card',
        'failed',
        GREATEST(o.total_amount, 1.00),
        o.currency_code,
        'TXN-' || LPAD(o.order_id::text, 9, '0') || '-0',
        NULL,
        (ARRAY['Insufficient funds', 'Gateway timeout', 'Card verification failed', '3DS challenge abandoned'])[1 + (o.order_id % 4)],
        o.order_date,
        o.order_date
    FROM retail.orders o
    WHERE o.order_status IN ('delivered', 'shipped')
      AND (o.order_id % 33) = 0;

    RAISE NOTICE 'Seeded payments successfully.';
END $$;
