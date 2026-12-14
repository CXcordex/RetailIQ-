-- ============================================================================
-- RetailIQ: 01_customer_functions.sql
-- Purpose : Customer analytics & segmentation stored functions.
-- ============================================================================

-- 1. Calculate historical Customer Lifetime Value (net of refunds, excluding cancelled)
CREATE OR REPLACE FUNCTION retail.calculate_customer_lifetime_value(p_customer_id BIGINT)
RETURNS NUMERIC(14, 2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_exists BOOLEAN;
    v_gross  NUMERIC(14, 2);
    v_refund NUMERIC(14, 2);
BEGIN
    SELECT EXISTS(SELECT 1 FROM retail.customers WHERE customer_id = p_customer_id)
    INTO v_exists;

    IF NOT v_exists THEN
        RAISE EXCEPTION 'Customer ID % does not exist.', p_customer_id
            USING ERRCODE = 'no_data_found';
    END IF;

    SELECT COALESCE(SUM(total_amount), 0.00)
    INTO v_gross
    FROM retail.orders
    WHERE customer_id = p_customer_id
      AND order_status NOT IN ('cancelled', 'pending');

    SELECT COALESCE(SUM(refund_amount), 0.00)
    INTO v_refund
    FROM retail.returns
    WHERE customer_id = p_customer_id
      AND return_status = 'refunded';

    RETURN GREATEST(ROUND((v_gross - v_refund)::numeric, 2), 0.00);
END;
$$;

-- 2. Determine customer behavioral segment based on spend & frequency
CREATE OR REPLACE FUNCTION retail.get_customer_segment(p_customer_id BIGINT)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_clv        NUMERIC(14, 2);
    v_order_cnt  INT;
    v_last_order TIMESTAMPTZ;
BEGIN
    v_clv := retail.calculate_customer_lifetime_value(p_customer_id);

    SELECT COUNT(*), MAX(order_date)
    INTO v_order_cnt, v_last_order
    FROM retail.orders
    WHERE customer_id = p_customer_id
      AND order_status NOT IN ('cancelled', 'refunded');

    IF v_order_cnt = 0 THEN
        RETURN 'Prospect';
    ELSIF v_last_order < NOW() - INTERVAL '180 days' THEN
        RETURN CASE WHEN v_clv >= 1000 THEN 'At-Risk High Value' ELSE 'Dormant' END;
    ELSIF v_clv >= 2500 AND v_order_cnt >= 10 THEN
        RETURN 'VIP Champion';
    ELSIF v_clv >= 1000 OR v_order_cnt >= 5 THEN
        RETURN 'Loyal Regular';
    ELSIF v_order_cnt = 1 THEN
        RETURN 'New Buyer';
    ELSE
        RETURN 'Active Developing';
    END IF;
END;
$$;

-- 3. Calculate 30-day cohort retention percentage for a given cohort month
CREATE OR REPLACE FUNCTION retail.calculate_customer_retention(p_cohort_month DATE)
RETURNS NUMERIC(6, 2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_cohort_start DATE := DATE_TRUNC('month', p_cohort_month)::date;
    v_cohort_size  INT;
    v_retained     INT;
BEGIN
    IF p_cohort_month IS NULL THEN
        RAISE EXCEPTION 'Cohort month cannot be NULL.';
    END IF;

    WITH first_orders AS (
        SELECT
            customer_id,
            DATE_TRUNC('month', MIN(order_date))::date AS cohort_month
        FROM retail.orders
        WHERE order_status NOT IN ('cancelled')
        GROUP BY customer_id
    ),
    cohort_customers AS (
        SELECT customer_id FROM first_orders WHERE cohort_month = v_cohort_start
    ),
    next_month_buyers AS (
        SELECT DISTINCT o.customer_id
        FROM retail.orders o
        JOIN cohort_customers cc ON cc.customer_id = o.customer_id
        WHERE o.order_status NOT IN ('cancelled')
          AND DATE_TRUNC('month', o.order_date)::date = (v_cohort_start + INTERVAL '1 month')::date
    )
    SELECT
        (SELECT COUNT(*) FROM cohort_customers),
        (SELECT COUNT(*) FROM next_month_buyers)
    INTO v_cohort_size, v_retained;

    IF v_cohort_size = 0 THEN
        RETURN 0.00;
    END IF;

    RETURN ROUND((v_retained::numeric / v_cohort_size::numeric) * 100.0, 2);
END;
$$;
