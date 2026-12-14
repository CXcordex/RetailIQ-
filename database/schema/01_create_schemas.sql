-- ============================================================================
-- RetailIQ: 01_create_schemas.sql
-- Purpose : Create logical PostgreSQL schemas for separation of concerns.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS retail;
CREATE SCHEMA IF NOT EXISTS analytics;
CREATE SCHEMA IF NOT EXISTS security;
CREATE SCHEMA IF NOT EXISTS audit;

COMMENT ON SCHEMA retail IS 'Core operational OLTP retail tables, functions, procedures, and triggers.';
COMMENT ON SCHEMA analytics IS 'Analytical views, materialized views, partitioned fact tables, and BI reporting.';
COMMENT ON SCHEMA security IS 'Masked customer views, row-level security helpers, and restricted access objects.';
COMMENT ON SCHEMA audit IS 'Immutable audit trail and change-tracking tables.';
