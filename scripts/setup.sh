#!/usr/bin/env bash
set -euo pipefail

PROFILE="${1:-large}"
if [ ! -f ".env" ]; then
    cp .env.example .env
    echo "[RetailIQ] Created .env from .env.example."
fi

export DATASET_PROFILE="$PROFILE"
docker compose up -d

echo "[RetailIQ] Waiting for PostgreSQL healthcheck..."
for i in $(seq 1 40); do
    STATUS=$(docker inspect --format '{{.State.Health.Status}}' retailiq-postgres 2>/dev/null || echo "starting")
    if [ "$STATUS" = "healthy" ]; then
        echo "[RetailIQ] PostgreSQL is healthy and initialized!"
        exit 0
    fi
    sleep 3
done

echo "[RetailIQ] Timed out waiting for retailiq-postgres." >&2
exit 1
