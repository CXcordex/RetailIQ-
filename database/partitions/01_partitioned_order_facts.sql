-- ============================================================================
-- RetailIQ: 01_partitioned_order_facts.sql
-- Purpose : Range-partitioned analytical fact table for high-volume historical
--           order analytics with partition pruning and valid FKs.
-- ============================================================================

CREATE TABLE IF NOT EXISTS analytics.fact_order_events (
    event_id        BIGINT GENERATED ALWAYS AS IDENTITY,
    order_id        BIGINT         NOT NULL,
    customer_id     BIGINT         NOT NULL,
    warehouse_id    INT            NOT NULL,
    event_month     DATE           NOT NULL,
    order_date      TIMESTAMPTZ    NOT NULL,
    order_status    VARCHAR(20)    NOT NULL,
    total_amount    NUMERIC(12, 2) NOT NULL,
    discount_amount NUMERIC(12, 2) NOT NULL,
    tax_amount      NUMERIC(12, 2) NOT NULL,
    PRIMARY KEY (event_id, event_month),
    CONSTRAINT uq_fact_order_month UNIQUE (order_id, event_month),
    CONSTRAINT fk_fact_customer FOREIGN KEY (customer_id) REFERENCES retail.customers(customer_id) ON DELETE RESTRICT,
    CONSTRAINT fk_fact_warehouse FOREIGN KEY (warehouse_id) REFERENCES retail.warehouses(warehouse_id) ON DELETE RESTRICT
) PARTITION BY RANGE (event_month);

-- Create quarterly partitions from 2024-Q1 through 2027-Q1 + default partition
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2024_q1
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2024-01-01') TO ('2024-04-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2024_q2
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2024-04-01') TO ('2024-07-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2024_q3
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2024-07-01') TO ('2024-10-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2024_q4
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2024-10-01') TO ('2025-01-01');

CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2025_q1
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2025_q2
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2025-04-01') TO ('2025-07-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2025_q3
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2025-07-01') TO ('2025-10-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2025_q4
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2025-10-01') TO ('2026-01-01');

CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2026_q1
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2026-01-01') TO ('2026-04-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2026_q2
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2026-04-01') TO ('2026-07-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2026_q3
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2026-07-01') TO ('2026-10-01');
CREATE TABLE IF NOT EXISTS analytics.fact_order_events_2026_q4
    PARTITION OF analytics.fact_order_events FOR VALUES FROM ('2026-10-01') TO ('2027-01-01');

CREATE TABLE IF NOT EXISTS analytics.fact_order_events_default
    PARTITION OF analytics.fact_order_events DEFAULT;

CREATE INDEX IF NOT EXISTS idx_fact_order_events_status_date
    ON analytics.fact_order_events (order_status, order_date);

-- Procedure to sync retail.orders into the partitioned analytical fact table
CREATE OR REPLACE PROCEDURE analytics.sp_sync_fact_order_events()
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO analytics.fact_order_events (
        order_id, customer_id, warehouse_id, event_month, order_date,
        order_status, total_amount, discount_amount, tax_amount
    )
    SELECT
        o.order_id,
        o.customer_id,
        o.warehouse_id,
        DATE_TRUNC('month', o.order_date)::date,
        o.order_date,
        o.order_status,
        o.total_amount,
        o.discount_amount,
        o.tax_amount
    FROM retail.orders o
    ON CONFLICT (order_id, event_month) DO UPDATE
        SET order_status    = EXCLUDED.order_status,
            total_amount    = EXCLUDED.total_amount,
            discount_amount = EXCLUDED.discount_amount,
            tax_amount      = EXCLUDED.tax_amount;
END;
$$;
