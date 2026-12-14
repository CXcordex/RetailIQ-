-- ============================================================================
-- RetailIQ: 02_rls_and_masking.sql
-- Purpose : Customer PII masking view and Row-Level Security (RLS) policies.
-- ============================================================================

-- 1. Secure Masked Customer View (exposes zero raw PII)
CREATE OR REPLACE VIEW security.v_customers_masked AS
SELECT
    customer_id,
    customer_code,
    LEFT(first_name, 1) || '***' AS first_name_masked,
    LEFT(last_name, 1) || '***' AS last_name_masked,
    REGEXP_REPLACE(email, '(^.).*(@.*$)', '\1***\2') AS email_masked,
    CASE
        WHEN phone IS NOT NULL THEN '***-***-' || RIGHT(phone, 4)
        ELSE NULL
    END AS phone_masked,
    EXTRACT(YEAR FROM date_of_birth)::int AS birth_year,
    customer_tier,
    is_active,
    created_at
FROM retail.customers;

GRANT SELECT ON security.v_customers_masked TO retail_admin, retail_analyst, finance_manager, retail_readonly;

-- 2. Row-Level Security on retail.customer_addresses
ALTER TABLE retail.customer_addresses ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS p_addresses_admin_finance ON retail.customer_addresses;
CREATE POLICY p_addresses_admin_finance
    ON retail.customer_addresses
    FOR ALL
    TO retail_admin, finance_manager
    USING (TRUE)
    WITH CHECK (TRUE);

DROP POLICY IF EXISTS p_addresses_inventory_shipping_only ON retail.customer_addresses;
CREATE POLICY p_addresses_inventory_shipping_only
    ON retail.customer_addresses
    FOR SELECT
    TO inventory_manager
    USING (address_type = 'shipping');
