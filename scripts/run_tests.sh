#!/usr/bin/env bash
set -euo pipefail

DB_USER="${POSTGRES_USER:-retailiq_owner}"
DB_NAME="${POSTGRES_DB:-retailiq}"

for file in tests/schema_tests.sql tests/data_integrity_tests.sql tests/function_tests.sql \
            tests/procedure_tests.sql tests/trigger_tests.sql tests/analytics_tests.sql tests/security_tests.sql; do
    echo "[RetailIQ Test] Running $file..."
    docker exec -i retailiq-postgres psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME" < "$file"
done

echo "[RetailIQ Test] ALL 7 TEST SUITES PASSED!"
