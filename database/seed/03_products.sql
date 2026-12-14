-- ============================================================================
-- RetailIQ: 03_products.sql
-- Purpose : Seed products, product_suppliers, and product_discounts.
--           Profile 'large' = 2,000 products; 'small' = 200 products.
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
    v_prod_count    INT  := CASE WHEN v_profile = 'small' THEN 200 ELSE 2000 END;
    v_existing      INT;
BEGIN
    SELECT COUNT(*) INTO v_existing FROM retail.products;
    IF v_existing >= v_prod_count THEN
        RAISE NOTICE 'Products already seeded (% rows). Skipping.', v_existing;
        RETURN;
    END IF;

    WITH leaf_cats AS (
        SELECT category_id, category_name,
               ROW_NUMBER() OVER (ORDER BY category_id) AS rn,
               COUNT(*) OVER () AS total_cats
        FROM retail.categories
        WHERE parent_category_id IS NOT NULL
    ),
    prod_raw AS (
        SELECT
            gs,
            ROUND((8.00 + (random() * 420.00))::numeric, 2) AS cost_val
        FROM generate_series(1, v_prod_count) AS gs
    )
    INSERT INTO retail.products (
        sku, product_name, category_id, brand, description,
        unit_cost, unit_price, tax_rate, weight_kg, attributes, is_active
    )
    SELECT
        'SKU-' || LPAD(pr.gs::text, 6, '0'),
        (ARRAY['Pro', 'Ultra', 'Essential', 'Classic', 'Elite', 'Compact', 'Eco', 'Smart', 'Studio', 'Prime'])[1 + (pr.gs % 10)]
            || ' ' || lc.category_name || ' Model ' || (100 + pr.gs),
        lc.category_id,
        (ARRAY['Aether', 'Lumina', 'Kinetix', 'Veloce', 'Nordic', 'Solstice', 'Zenith', 'CraftCo', 'Terra', 'Pulse', 'Cobalt', 'Ember'])[1 + (pr.gs % 12)],
        'High-quality ' || LOWER(lc.category_name) || ' engineered for everyday reliability and performance. Series ' || (1 + (pr.gs % 5)),
        pr.cost_val,
        ROUND((pr.cost_val * (1.35 + (random() * 0.85)))::numeric, 2),
        CASE WHEN lc.category_name LIKE '%Clothing%' OR lc.category_name = 'Footwear' THEN 0.0600 ELSE 0.0825 END,
        ROUND((0.20 + random() * 14.5)::numeric, 3),
        jsonb_build_object(
            'color', (ARRAY['Black', 'White', 'Silver', 'Navy', 'Forest', 'Sand'])[1 + (pr.gs % 6)],
            'warranty_months', (ARRAY[12, 24, 36, 6])[1 + (pr.gs % 4)],
            'eco_certified', (pr.gs % 3 = 0),
            'edition', CASE WHEN pr.gs % 5 = 0 THEN 'limited' ELSE 'standard' END
        ),
        (pr.gs % 40 <> 0)
    FROM prod_raw pr
    JOIN leaf_cats lc ON lc.rn = 1 + ((pr.gs - 1) % lc.total_cats)
    ON CONFLICT (sku) DO NOTHING;

    -- Link each product to 1 primary supplier + 1 secondary supplier (for ~40% of products)
    WITH sup_list AS (
        SELECT supplier_id, lead_time_days, ROW_NUMBER() OVER (ORDER BY supplier_id) AS rn, COUNT(*) OVER () AS cnt
        FROM retail.suppliers
    )
    INSERT INTO retail.product_suppliers (
        product_id, supplier_id, supplier_sku, supply_cost, min_order_qty, lead_time_days, is_primary
    )
    SELECT
        p.product_id,
        s.supplier_id,
        'SUP-' || s.supplier_id || '-' || p.sku,
        ROUND((p.unit_cost * 0.92)::numeric, 2),
        10 + ((p.product_id % 5) * 10)::int,
        s.lead_time_days,
        TRUE
    FROM retail.products p
    JOIN sup_list s ON s.rn = 1 + ((p.product_id - 1) % s.cnt)
    ON CONFLICT (product_id, supplier_id) DO NOTHING;

    WITH sup_list AS (
        SELECT supplier_id, lead_time_days, ROW_NUMBER() OVER (ORDER BY supplier_id) AS rn, COUNT(*) OVER () AS cnt
        FROM retail.suppliers
    )
    INSERT INTO retail.product_suppliers (
        product_id, supplier_id, supplier_sku, supply_cost, min_order_qty, lead_time_days, is_primary
    )
    SELECT
        p.product_id,
        s.supplier_id,
        'ALT-' || s.supplier_id || '-' || p.sku,
        ROUND((p.unit_cost * 0.98)::numeric, 2),
        20,
        s.lead_time_days + 2,
        FALSE
    FROM retail.products p
    JOIN sup_list s ON s.rn = 1 + ((p.product_id + 17) % s.cnt)
    WHERE p.product_id % 5 IN (0, 1)
    ON CONFLICT (product_id, supplier_id) DO NOTHING;

    -- Link ~25% of products to promotional discounts
    WITH disc_list AS (
        SELECT discount_id, ROW_NUMBER() OVER (ORDER BY discount_id) AS rn, COUNT(*) OVER () AS cnt
        FROM retail.discounts
    )
    INSERT INTO retail.product_discounts (product_id, discount_id)
    SELECT p.product_id, d.discount_id
    FROM retail.products p
    JOIN disc_list d ON d.rn = 1 + (p.product_id % d.cnt)
    WHERE p.product_id % 4 = 0
    ON CONFLICT (product_id, discount_id) DO NOTHING;

    RAISE NOTICE 'Seeded % products, supplier mappings, and discount mappings.', v_prod_count;
END $$;
