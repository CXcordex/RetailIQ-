-- ============================================================================
-- RetailIQ: 02_customers.sql
-- Purpose : Seed customers and customer_addresses.
--           Profile 'large' = 10,000 customers; 'small' = 500 customers.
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
    v_cust_count    INT  := CASE WHEN v_profile = 'small' THEN 500 ELSE 10000 END;
    v_existing      INT;
BEGIN
    SELECT COUNT(*) INTO v_existing FROM retail.customers;
    IF v_existing >= v_cust_count THEN
        RAISE NOTICE 'Customers already seeded (% rows). Skipping.', v_existing;
        RETURN;
    END IF;

    INSERT INTO retail.customers (
        customer_code, first_name, last_name, email, phone,
        date_of_birth, customer_tier, is_active, created_at
    )
    SELECT
        'CUST-' || LPAD(gs::text, 6, '0'),
        (ARRAY['James', 'Mary', 'Robert', 'Patricia', 'John', 'Jennifer', 'Michael', 'Linda', 'David', 'Elizabeth',
               'William', 'Barbara', 'Richard', 'Susan', 'Joseph', 'Jessica', 'Thomas', 'Sarah', 'Christopher', 'Karen',
               'Daniel', 'Lisa', 'Matthew', 'Nancy', 'Anthony', 'Betty', 'Mark', 'Sandra', 'Donald', 'Ashley'])[1 + (gs % 30)],
        (ARRAY['Smith', 'Johnson', 'Williams', 'Brown', 'Jones', 'Garcia', 'Miller', 'Davis', 'Rodriguez', 'Martinez',
               'Hernandez', 'Lopez', 'Gonzalez', 'Wilson', 'Anderson', 'Thomas', 'Taylor', 'Moore', 'Jackson', 'Martin',
               'Lee', 'Perez', 'Thompson', 'White', 'Harris', 'Sanchez', 'Clark', 'Ramirez', 'Lewis', 'Robinson'])[1 + ((gs * 7) % 30)],
        'customer.' || gs || '@retailiq-demo.example.com',
        '+1-555-' || LPAD((100 + (gs % 899))::text, 3, '0') || '-' || LPAD((1000 + ((gs * 13) % 8999))::text, 4, '0'),
        DATE '1955-01-01' + ((gs * 17) % 18000),
        CASE
            WHEN gs % 20 = 0 THEN 'platinum'
            WHEN gs % 10 IN (1, 2) THEN 'gold'
            WHEN gs % 4 = 0 THEN 'silver'
            ELSE 'standard'
        END,
        (gs % 50 <> 0),
        NOW() - INTERVAL '30 months' + (random() * INTERVAL '28 months')
    FROM generate_series(1, v_cust_count) AS gs
    ON CONFLICT (customer_code) DO NOTHING;

    -- Seed 1 primary shipping address per customer + 35% secondary billing address
    INSERT INTO retail.customer_addresses (
        customer_id, address_type, street_line1, city, state_province,
        postal_code, country_code, region, is_default
    )
    SELECT
        c.customer_id,
        'shipping',
        (100 + (c.customer_id % 9800))::text || ' ' ||
            (ARRAY['Main St', 'Oak Ave', 'Maple Dr', 'Cedar Ln', 'Pine Rd', 'Elm Blvd', 'Washington Ave', 'Park Pl'])[1 + (c.customer_id % 8)],
        loc.city,
        loc.state_code,
        LPAD((10000 + (c.customer_id % 89999))::text, 5, '0'),
        'US',
        loc.region,
        TRUE
    FROM retail.customers c
    CROSS JOIN LATERAL (
        SELECT * FROM (VALUES
            ('New York', 'NY', 'Northeast'),
            ('Boston', 'MA', 'Northeast'),
            ('Philadelphia', 'PA', 'Northeast'),
            ('Atlanta', 'GA', 'Southeast'),
            ('Miami', 'FL', 'Southeast'),
            ('Charlotte', 'NC', 'Southeast'),
            ('Chicago', 'IL', 'Midwest'),
            ('Columbus', 'OH', 'Midwest'),
            ('Minneapolis', 'MN', 'Midwest'),
            ('Dallas', 'TX', 'Southwest'),
            ('Austin', 'TX', 'Southwest'),
            ('Phoenix', 'AZ', 'Southwest'),
            ('Los Angeles', 'CA', 'West'),
            ('Seattle', 'WA', 'West'),
            ('Denver', 'CO', 'West')
        ) AS t(city, state_code, region)
        OFFSET (c.customer_id % 15) LIMIT 1
    ) AS loc
    WHERE NOT EXISTS (
        SELECT 1 FROM retail.customer_addresses ca WHERE ca.customer_id = c.customer_id
    );

    RAISE NOTICE 'Seeded % customers and their shipping addresses.', v_cust_count;
END $$;
