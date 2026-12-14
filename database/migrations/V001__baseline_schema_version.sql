-- ============================================================================
-- RetailIQ: V001__baseline_schema_version.sql
-- Purpose : Non-destructive migration tracking table for incremental updates.
-- ============================================================================

CREATE TABLE IF NOT EXISTS retail.schema_migrations (
    version_id   VARCHAR(30) PRIMARY KEY,
    description  TEXT        NOT NULL,
    applied_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    applied_by   VARCHAR(100) NOT NULL DEFAULT CURRENT_USER
);

INSERT INTO retail.schema_migrations (version_id, description)
VALUES ('V001', 'Initial RetailIQ 20-table 3NF schema, functions, procedures, triggers, views, partitions, and security')
ON CONFLICT (version_id) DO NOTHING;
