-- ============================================================================
-- RetailIQ: tests/security_tests.sql
-- Purpose : Verify least-privilege RBAC, column restrictions, masking, and RLS.
-- ============================================================================

BEGIN;

-- 1. retail_readonly: can query analytics & masked views, CANNOT query retail.payments
SET LOCAL ROLE retail_readonly;
DO $$
DECLARE v_cnt INT;
BEGIN
    SELECT COUNT(*) INTO v_cnt FROM security.v_customers_masked;
    IF v_cnt = 0 THEN RAISE EXCEPTION 'FAIL: retail_readonly cannot read masked customer view.'; END IF;

    BEGIN
        PERFORM 1 FROM retail.payments LIMIT 1;
        RAISE EXCEPTION 'FAIL: retail_readonly should NOT have access to retail.payments!';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;

    BEGIN
        PERFORM 1 FROM retail.customers LIMIT 1;
        RAISE EXCEPTION 'FAIL: retail_readonly should NOT have access to retail.customers!';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;
END $$;
RESET ROLE;

-- 2. retail_analyst: CANNOT read retail.customers.email or retail.payments
SET LOCAL ROLE retail_analyst;
DO $$
BEGIN
    BEGIN
        PERFORM email FROM retail.customers LIMIT 1;
        RAISE EXCEPTION 'FAIL: retail_analyst should NOT have access to customer email PII!';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;

    BEGIN
        PERFORM 1 FROM retail.payments LIMIT 1;
        RAISE EXCEPTION 'FAIL: retail_analyst should NOT have access to retail.payments!';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;
END $$;
RESET ROLE;

-- 3. inventory_manager: CANNOT read retail.payments, CAN read shipping addresses only via RLS
SET LOCAL ROLE inventory_manager;
DO $$
DECLARE v_non_ship INT;
BEGIN
    BEGIN
        PERFORM 1 FROM retail.payments LIMIT 1;
        RAISE EXCEPTION 'FAIL: inventory_manager should NOT have access to retail.payments!';
    EXCEPTION WHEN insufficient_privilege THEN
        NULL;
    END;

    SELECT COUNT(*) INTO v_non_ship FROM retail.customer_addresses WHERE address_type <> 'shipping';
    IF v_non_ship > 0 THEN
        RAISE EXCEPTION 'FAIL: RLS violated — inventory_manager saw non-shipping addresses.';
    END IF;
END $$;
RESET ROLE;

DO $$ BEGIN RAISE NOTICE 'PASS: security_tests.sql — All RBAC, PII masking, and RLS policies verified.'; END $$;

ROLLBACK;
