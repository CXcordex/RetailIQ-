-- ============================================================================
-- RetailIQ: 03_order_revenue_functions.sql
-- Purpose : Order total calculation and monthly revenue reporting functions.
-- ============================================================================

-- 9. Calculate authoritative order total from order_items + shipping_cost
CREATE OR REPLACE FUNCTION retail.calculate_order_total(p_order_id BIGINT)
RETURNS NUMERIC(14, 2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_shipping NUMERIC(10, 2);
    v_items    NUMERIC(14, 2);
BEGIN
    SELECT shipping_cost INTO v_shipping
    FROM retail.orders
    WHERE order_id = p_order_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order ID % not found.', p_order_id
            USING ERRCODE = 'no_data_found';
    END IF;

    SELECT COALESCE(SUM(line_total), 0.00)
    INTO v_items
    FROM retail.order_items
    WHERE order_id = p_order_id;

    RETURN ROUND((v_items + v_shipping)::numeric, 2);
END;
$$;

-- 10. Get total recognized monthly revenue for a given year and month
CREATE OR REPLACE FUNCTION analytics.get_monthly_revenue(
    p_year  INT,
    p_month INT
)
RETURNS NUMERIC(14, 2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_start TIMESTAMPTZ;
    v_end   TIMESTAMPTZ;
    v_rev   NUMERIC(14, 2);
BEGIN
    IF p_month < 1 OR p_month > 12 THEN
        RAISE EXCEPTION 'Invalid month %: must be between 1 and 12.', p_month;
    END IF;

    v_start := make_timestamptz(p_year, p_month, 1, 0, 0, 0);
    v_end   := v_start + INTERVAL '1 month';

    SELECT COALESCE(SUM(total_amount), 0.00)
    INTO v_rev
    FROM retail.orders
    WHERE order_date >= v_start
      AND order_date < v_end
      AND order_status IN ('confirmed', 'processing', 'shipped', 'delivered');

    RETURN v_rev;
END;
$$;
