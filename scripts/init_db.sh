#!/usr/bin/env bash
# ============================================================================
# RetailIQ: Docker Entrypoint Initialization Script
# Executes all SQL scripts in strict dependency order on first volume creation.
# ============================================================================
set -euo pipefail

DB_NAME="${POSTGRES_DB:-retailiq}"
DB_USER="${POSTGRES_USER:-retailiq_owner}"
PROFILE="${DATASET_PROFILE:-large}"
SEED_VAL="${SEED_RANDOM_SEED:-0.42}"

run_sql_file() {
    local file="$1"
    echo "[RetailIQ Init] Executing: $file"
    psql -v ON_ERROR_STOP=1 \
         -U "$DB_USER" \
         -d "$DB_NAME" \
         -v dataset_profile="$PROFILE" \
         -v seed_val="$SEED_VAL" \
         -v admin_pw="${RETAIL_ADMIN_PASSWORD:-change_me_admin_pw}" \
         -v analyst_pw="${RETAIL_ANALYST_PASSWORD:-change_me_analyst_pw}" \
         -v inventory_pw="${INVENTORY_MANAGER_PASSWORD:-change_me_inventory_pw}" \
         -v finance_pw="${FINANCE_MANAGER_PASSWORD:-change_me_finance_pw}" \
         -v readonly_pw="${RETAIL_READONLY_PASSWORD:-change_me_readonly_pw}" \
         -f "$file"
}

run_sql_dir() {
    local dir="$1"
    if [ -d "$dir" ]; then
        for f in $(find "$dir" -maxdepth 1 -name '*.sql' | sort); do
            run_sql_file "$f"
        done
    fi
}

echo "[RetailIQ Init] Starting initialization (profile=$PROFILE, seed=$SEED_VAL)..."

run_sql_dir "/retailiq/database/schema"
run_sql_dir "/retailiq/database/partitions"
run_sql_dir "/retailiq/database/functions"
run_sql_dir "/retailiq/database/procedures"
run_sql_dir "/retailiq/database/seed"
echo "[RetailIQ Init] Syncing partitioned fact_order_events..."
psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME" -c "CALL analytics.sp_sync_fact_order_events();"
run_sql_dir "/retailiq/database/triggers"
run_sql_dir "/retailiq/database/indexes"
run_sql_dir "/retailiq/database/views"
run_sql_dir "/retailiq/database/materialized_views"
run_sql_dir "/retailiq/database/security"

echo "[RetailIQ Init] Running ANALYZE across all schemas..."
psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME" -c "ANALYZE;"

echo "[RetailIQ Init] Database initialization completed successfully."
