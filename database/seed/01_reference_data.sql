-- ============================================================================
-- RetailIQ: 01_reference_data.sql
-- Purpose : Seed reference tables (categories, warehouses, suppliers, discounts).
--           Reproducible via setseed() and safe to rerun (ON CONFLICT DO NOTHING).
-- ============================================================================

\if :{?seed_val}
\else
\set seed_val 0.42
\endif

SELECT setseed(:seed_val);

-- 1. Categories: 6 Top-Level + 24 Subcategories = 30 Categories
INSERT INTO retail.categories (parent_category_id, category_name, category_slug, description)
VALUES
    (NULL, 'Electronics', 'electronics', 'Consumer electronics, computing, and smart devices'),
    (NULL, 'Apparel & Fashion', 'apparel-fashion', 'Clothing, footwear, and fashion accessories'),
    (NULL, 'Home & Kitchen', 'home-kitchen', 'Appliances, furniture, cookware, and home decor'),
    (NULL, 'Sports & Outdoors', 'sports-outdoors', 'Fitness equipment, camping gear, and athletic apparel'),
    (NULL, 'Beauty & Personal Care', 'beauty-personal-care', 'Skincare, grooming, fragrances, and wellness'),
    (NULL, 'Books & Media', 'books-media', 'Books, audiobooks, vinyl, and educational media')
ON CONFLICT (category_slug) DO NOTHING;

WITH parents AS (
    SELECT category_id, category_slug FROM retail.categories WHERE parent_category_id IS NULL
),
subcats(parent_slug, name, slug, descr) AS (
    VALUES
        ('electronics', 'Smartphones & Accessories', 'smartphones-accessories', 'Mobile phones, cases, chargers, and screen protectors'),
        ('electronics', 'Laptops & Computers', 'laptops-computers', 'Notebooks, desktops, monitors, and peripherals'),
        ('electronics', 'Audio & Headphones', 'audio-headphones', 'Wireless earbuds, studio headphones, and smart speakers'),
        ('electronics', 'Smart Home & IoT', 'smart-home-iot', 'Smart lighting, thermostats, and home security cameras'),
        ('apparel-fashion', 'Men''s Clothing', 'mens-clothing', 'Shirts, denim, outerwear, and formalwear for men'),
        ('apparel-fashion', 'Women''s Clothing', 'womens-clothing', 'Dresses, tops, activewear, and outerwear for women'),
        ('apparel-fashion', 'Footwear', 'footwear', 'Running shoes, boots, casual sneakers, and sandals'),
        ('apparel-fashion', 'Watches & Accessories', 'watches-accessories', 'Wristwatches, belts, sunglasses, and bags'),
        ('home-kitchen', 'Kitchen Appliances', 'kitchen-appliances', 'Coffee makers, air fryers, blenders, and mixers'),
        ('home-kitchen', 'Cookware & Dining', 'cookware-dining', 'Skillets, knife sets, dinnerware, and glassware'),
        ('home-kitchen', 'Furniture & Lighting', 'furniture-lighting', 'Desks, ergonomic chairs, lamps, and shelving'),
        ('home-kitchen', 'Bedding & Bath', 'bedding-bath', 'Sheets, pillows, towels, and bath organizers'),
        ('sports-outdoors', 'Fitness & Training', 'fitness-training', 'Dumbbells, yoga mats, resistance bands, and trackers'),
        ('sports-outdoors', 'Camping & Hiking', 'camping-hiking', 'Tents, sleeping bags, backpacks, and lanterns'),
        ('sports-outdoors', 'Cycling & Scooters', 'cycling-scooters', 'Helmets, bike lights, locks, and commuter gear'),
        ('sports-outdoors', 'Team Sports', 'team-sports', 'Basketballs, soccer gear, tennis rackets, and apparel'),
        ('beauty-personal-care', 'Skincare', 'skincare', 'Cleansers, serums, moisturizers, and sunscreens'),
        ('beauty-personal-care', 'Hair Care', 'hair-care', 'Shampoos, conditioners, styling tools, and treatments'),
        ('beauty-personal-care', 'Fragrances', 'fragrances', 'Eau de parfum, cologne, and essential oil blends'),
        ('beauty-personal-care', 'Grooming & Shaving', 'grooming-shaving', 'Electric trimmers, razors, and beard care kits'),
        ('books-media', 'Fiction & Literature', 'fiction-literature', 'Contemporary fiction, classics, and sci-fi novels'),
        ('books-media', 'Business & Technology', 'business-technology', 'Software engineering, data science, and leadership books'),
        ('books-media', 'Health & Lifestyle', 'health-lifestyle', 'Cookbooks, mindfulness, and nutrition guides'),
        ('books-media', 'Kids & Educational', 'kids-educational', 'STEM kits, children''s books, and learning workbooks')
)
INSERT INTO retail.categories (parent_category_id, category_name, category_slug, description)
SELECT p.category_id, s.name, s.slug, s.descr
FROM subcats s
JOIN parents p ON p.category_slug = s.parent_slug
ON CONFLICT (category_slug) DO NOTHING;

-- 2. Warehouses: 10 Fulfillment Centers
INSERT INTO retail.warehouses (warehouse_code, warehouse_name, city, state_province, country_code, region, capacity_units)
VALUES
    ('WH-NE-01', 'Newark Fulfillment Hub', 'Newark', 'NJ', 'US', 'Northeast', 250000),
    ('WH-NE-02', 'Boston Regional Depot', 'Boston', 'MA', 'US', 'Northeast', 150000),
    ('WH-SE-01', 'Atlanta Southeast Hub', 'Atlanta', 'GA', 'US', 'Southeast', 220000),
    ('WH-SE-02', 'Miami Coastal Center', 'Miami', 'FL', 'US', 'Southeast', 140000),
    ('WH-MW-01', 'Chicago Midwest Hub', 'Chicago', 'IL', 'US', 'Midwest', 260000),
    ('WH-MW-02', 'Columbus Distribution Center', 'Columbus', 'OH', 'US', 'Midwest', 180000),
    ('WH-SW-01', 'Dallas Southwest Hub', 'Dallas', 'TX', 'US', 'Southwest', 240000),
    ('WH-SW-02', 'Phoenix Desert Depot', 'Phoenix', 'AZ', 'US', 'Southwest', 160000),
    ('WH-WE-01', 'Los Angeles West Hub', 'Los Angeles', 'CA', 'US', 'West', 300000),
    ('WH-WE-02', 'Seattle Pacific Center', 'Seattle', 'WA', 'US', 'West', 175000)
ON CONFLICT (warehouse_code) DO NOTHING;

-- 3. Suppliers: 100 Vendors
INSERT INTO retail.suppliers (
    supplier_code, supplier_name, contact_name, contact_email, phone,
    country_code, lead_time_days, reliability_score
)
SELECT
    'SUP-' || LPAD(gs::text, 4, '0'),
    (ARRAY['Apex', 'Nova', 'Vertex', 'Summit', 'Pacific', 'Atlas', 'Pioneer', 'Horizon', 'Vanguard', 'Meridian'])[1 + (gs % 10)]
        || ' ' ||
    (ARRAY['Supply Co.', 'Industries', 'Logistics', 'Manufacturing', 'Wholesale', 'Trading', 'Global', 'Partners', 'Enterprises', 'Distribution'])[1 + ((gs / 10) % 10)]
        || ' #' || gs,
    'Contact ' || gs,
    'orders@supplier' || gs || '.example.com',
    '+1-555-' || LPAD((1000 + gs)::text, 4, '0'),
    (ARRAY['US', 'US', 'US', 'US', 'CA', 'DE', 'JP', 'CN', 'GB', 'MX'])[1 + (gs % 10)],
    3 + (gs % 18),
    ROUND((3.20 + (random() * 1.75))::numeric, 2)
FROM generate_series(1, 100) AS gs
ON CONFLICT (supplier_code) DO NOTHING;

-- 4. Promotional Discounts: 20 Campaigns spanning 24+ months
INSERT INTO retail.discounts (
    discount_code, discount_name, discount_type, discount_value,
    min_order_amount, max_discount_amount, starts_at, ends_at, is_active
)
SELECT
    'PROMO-' || LPAD(gs::text, 2, '0'),
    (ARRAY['Spring Refresh', 'Summer Splash', 'Back to School', 'Black Friday', 'Holiday Mega', 'New Year Clearance', 'VIP Loyalty', 'Flash Deal', 'Weekend Special', 'Tech Fest'])[1 + (gs % 10)] || ' ' || (2024 + (gs % 3)),
    CASE WHEN gs % 3 = 0 THEN 'fixed_amount' ELSE 'percentage' END,
    CASE WHEN gs % 3 = 0 THEN (10 + (gs % 5) * 5)::numeric(10,2) ELSE (5 + (gs % 6) * 5)::numeric(10,2) END,
    CASE WHEN gs % 2 = 0 THEN 50.00 ELSE 0.00 END,
    CASE WHEN gs % 3 = 0 THEN NULL ELSE 150.00 END,
    NOW() - INTERVAL '26 months' + ((gs - 1) * INTERVAL '38 days'),
    NOW() - INTERVAL '26 months' + ((gs - 1) * INTERVAL '38 days') + INTERVAL '30 days',
    (gs >= 18)
FROM generate_series(1, 20) AS gs
ON CONFLICT (discount_code) DO NOTHING;
