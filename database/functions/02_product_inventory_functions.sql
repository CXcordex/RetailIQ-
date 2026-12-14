-- ============================================================================
-- RetailIQ: 02_product_inventory_functions.sql
-- Purpose : Product pricing, margin, stock availability, turnover, and reorder functions.
-- ============================================================================

-- 4. Calculate product gross profit margin percentage
CREATE OR REPLACE FUNCTION retail.calculate_product_profit_margin(p_product_id BIGINT)
RETURNS NUMERIC(6, 2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_cost  NUMERIC(12, 2);
    v_price NUMERIC(12, 2);
BEGIN
    SELECT unit_cost, unit_price
    INTO v_cost, v_price
    FROM retail.products
    WHERE product_id = p_product_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product ID % not found.', p_product_id
            USING ERRCODE = 'no_data_found';
    END IF;

    IF v_price = 0 THEN
        RETURN 0.00;
    END IF;

    RETURN ROUND(((v_price - v_cost) / v_price) * 100.0, 2);
END;
$$;

-- 5. Get available (unreserved) stock for a product in a specific warehouse
CREATE OR REPLACE FUNCTION retail.get_available_stock(
    p_warehouse_id INT,
    p_product_id   BIGINT
)
RETURNS INT
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_avail INT;
BEGIN
    SELECT (quantity_on_hand - quantity_reserved)
    INTO v_avail
    FROM retail.inventory
    WHERE warehouse_id = p_warehouse_id
      AND product_id = p_product_id;

    IF NOT FOUND THEN
        RETURN 0;
    END IF;

    RETURN GREATEST(v_avail, 0);
END;
$$;

-- 6. Calculate discounted price for a product given an optional promo code
CREATE OR REPLACE FUNCTION retail.calculate_discounted_price(
    p_product_id    BIGINT,
    p_discount_code VARCHAR DEFAULT NULL
)
RETURNS NUMERIC(12, 2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_price      NUMERIC(12, 2);
    v_disc_type  VARCHAR(20);
    v_disc_val   NUMERIC(10, 2);
    v_max_disc   NUMERIC(12, 2);
    v_discount   NUMERIC(12, 2) := 0.00;
BEGIN
    SELECT unit_price INTO v_price
    FROM retail.products
    WHERE product_id = p_product_id AND is_active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active product ID % not found.', p_product_id
            USING ERRCODE = 'no_data_found';
    END IF;

    IF p_discount_code IS NULL THEN
        RETURN v_price;
    END IF;

    SELECT d.discount_type, d.discount_value, d.max_discount_amount
    INTO v_disc_type, v_disc_val, v_max_disc
    FROM retail.discounts d
    JOIN retail.product_discounts pd ON pd.discount_id = d.discount_id
    WHERE pd.product_id = p_product_id
      AND d.discount_code = p_discount_code
      AND d.is_active = TRUE
      AND NOW() BETWEEN d.starts_at AND d.ends_at;

    IF NOT FOUND THEN
        RETURN v_price;
    END IF;

    IF v_disc_type = 'percentage' THEN
        v_discount := ROUND((v_price * (v_disc_val / 100.0))::numeric, 2);
        IF v_max_disc IS NOT NULL THEN
            v_discount := LEAST(v_discount, v_max_disc);
        END IF;
    ELSE
        v_discount := v_disc_val;
    END IF;

    RETURN GREATEST(ROUND((v_price - v_discount)::numeric, 2), 0.00);
END;
$$;

-- 7. Calculate inventory turnover ratio = COGS sold over N days / average inventory value
CREATE OR REPLACE FUNCTION retail.calculate_inventory_turnover(
    p_product_id BIGINT,
    p_days       INT DEFAULT 365
)
RETURNS NUMERIC(10, 4)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_cogs_sold     NUMERIC(14, 2);
    v_inv_value     NUMERIC(14, 2);
BEGIN
    IF p_days <= 0 THEN
        RAISE EXCEPTION 'Window p_days must be positive (got %).', p_days;
    END IF;

    SELECT COALESCE(SUM(oi.quantity * oi.unit_cost), 0.00)
    INTO v_cogs_sold
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE oi.product_id = p_product_id
      AND o.order_status NOT IN ('cancelled', 'refunded')
      AND o.order_date >= NOW() - (p_days * INTERVAL '1 day');

    SELECT COALESCE(SUM(i.quantity_on_hand * p.unit_cost), 0.00)
    INTO v_inv_value
    FROM retail.inventory i
    JOIN retail.products p ON p.product_id = i.product_id
    WHERE i.product_id = p_product_id;

    IF v_inv_value = 0 THEN
        RETURN 0.0000;
    END IF;

    RETURN ROUND((v_cogs_sold / v_inv_value)::numeric, 4);
END;
$$;

-- 8. Calculate recommended reorder quantity based on 30-day sales velocity + safety stock
CREATE OR REPLACE FUNCTION retail.calculate_reorder_quantity(
    p_warehouse_id INT,
    p_product_id   BIGINT,
    p_lead_days    INT DEFAULT 7
)
RETURNS INT
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_avail          INT;
    v_reorder_lvl    INT;
    v_daily_velocity NUMERIC(10, 4);
    v_target_stock   INT;
BEGIN
    IF p_lead_days <= 0 THEN
        RAISE EXCEPTION 'Lead days must be positive.';
    END IF;

    SELECT (quantity_on_hand - quantity_reserved), reorder_level
    INTO v_avail, v_reorder_lvl
    FROM retail.inventory
    WHERE warehouse_id = p_warehouse_id AND product_id = p_product_id;

    IF NOT FOUND THEN
        RETURN 0;
    END IF;

    SELECT COALESCE(SUM(oi.quantity), 0)::numeric / 30.0
    INTO v_daily_velocity
    FROM retail.order_items oi
    JOIN retail.orders o ON o.order_id = oi.order_id
    WHERE o.warehouse_id = p_warehouse_id
      AND oi.product_id = p_product_id
      AND o.order_status NOT IN ('cancelled', 'refunded')
      AND o.order_date >= NOW() - INTERVAL '30 days';

    -- Target = (lead_time + 14 days coverage) * velocity + reorder_level safety buffer
    v_target_stock := CEIL(v_daily_velocity * (p_lead_days + 14))::int + v_reorder_lvl;

    RETURN GREATEST(v_target_stock - v_avail, 0);
END;
$$;
