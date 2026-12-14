-- ============================================================================
-- RetailIQ: transactions/concurrency_demo.sql
-- Purpose : Demonstrate isolation levels (READ COMMITTED vs REPEATABLE READ vs
--           SERIALIZABLE) and row-level locking (SELECT FOR UPDATE) to prevent
--           overselling under concurrent checkout requests.
-- ============================================================================

-- Demonstration 1: Row-level lock serialization with SELECT ... FOR UPDATE
-- If Session A and Session B concurrently run sp_create_order for the last
-- remaining unit of product P in warehouse W:
--   * Session A acquires FOR UPDATE lock on retail.inventory(W, P).
--   * Session B blocks on FOR UPDATE until Session A commits or rolls back.
--   * Once Session A commits, Session B reads the updated quantity_reserved,
--     sees available = 0, and fails cleanly with "Insufficient stock".

BEGIN ISOLATION LEVEL READ COMMITTED;

SELECT warehouse_id, product_id, quantity_on_hand, quantity_reserved,
       (quantity_on_hand - quantity_reserved) AS available_stock
FROM retail.inventory
WHERE warehouse_id = 1 AND product_id = 1
FOR UPDATE;

-- Demonstration 2: SERIALIZABLE isolation for strict financial/inventory invariants
ROLLBACK;

BEGIN ISOLATION LEVEL SERIALIZABLE;

SELECT COUNT(*) AS open_stock_alerts
FROM retail.stock_alerts
WHERE alert_status = 'open';

COMMIT;
