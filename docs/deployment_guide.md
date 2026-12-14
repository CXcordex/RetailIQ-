# RetailIQ Deployment Guide

## 1. Local Deployment with Docker Desktop (Windows PowerShell)

### Prerequisites
- Docker Desktop for Windows (with WSL2 backend running)
- Git

### Quick Start
```powershell
# 1. Copy environment template and customize passwords if desired
Copy-Item .env.example .env

# 2. Initialize PostgreSQL 17 with the full 'large' dataset (10k customers, 100k orders)
.\scripts\setup.ps1 -Profile large

# Optional: Include pgAdmin 4 (http://localhost:5050)
.\scripts\setup.ps1 -Profile large -WithPgAdmin

# Optional: Fast 'small' dataset profile for rapid development
.\scripts\setup.ps1 -Profile small -Reset
```

### How Docker Volume Initialization Works
- PostgreSQL runs `/docker-entrypoint-initdb.d/00_init.sh` **only when the `retailiq_pg_data` volume is empty**.
- Subsequent `docker compose restart` or `docker compose up -d` calls preserve all persisted data without re-running seed scripts.
- To perform a clean wipe and re-seed: `docker compose down -v` (or `.\scripts\setup.ps1 -Reset`).
- For non-destructive schema updates on an existing volume, apply incremental scripts in `database/migrations/` using `psql`:
  ```powershell
  Get-Content database/migrations/V001__baseline_schema_version.sql -Raw | docker exec -i retailiq-postgres psql -U retailiq_owner -d retailiq
  ```

---

## 2. Free-Tier Managed PostgreSQL (Neon / Supabase)

RetailIQ is 100% compatible with managed PostgreSQL 16/17 providers such as **Neon** or **Supabase** free tiers.

### Important Provider Constraints
1. **Storage Limits**: Free tiers typically provide 500 MB (Neon/Supabase). Use `DATASET_PROFILE=small` (~15 MB) instead of `large` (~120–180 MB with indexes) to stay well within free-tier quotas.
2. **Role Creation (`CREATE ROLE`)**: Managed providers restrict `SUPERUSER` and sometimes `CREATEROLE` on free tiers. If `01_roles_and_privileges.sql` encounters permission errors creating cluster-wide roles, create the roles via the provider's dashboard or skip `01_roles_and_privileges.sql` and use the provider's default database user.
3. **Materialized View Refresh**: Use `REFRESH MATERIALIZED VIEW CONCURRENTLY` outside transactions via `psql` or pg_cron (if enabled).

### Deploying to Neon / Supabase via `psql`
```powershell
$env:PGPASSWORD="your_cloud_password"
$HOST="ep-xxx.us-east-2.aws.neon.tech"
$USER="neondb_owner"
$DB="neondb"

# Execute in order (use dataset_profile=small for free tier)
# 1. database/schema/01..04
# 2. database/partitions/01_partitioned_order_facts.sql
# 3. database/functions/*
# 4. database/procedures/*
# 5. database/seed/* (with -v dataset_profile=small)
# 6. database/triggers/*, indexes/*, views/*, materialized_views/*
```

---

## 3. Connecting with pgAdmin 4 or DBeaver

- **Host**: `127.0.0.1` (Docker local) or your managed provider hostname
- **Port**: `5432`
- **Database**: `retailiq`
- **Username**: `retailiq_owner` (or `retail_analyst` for read-only BI exploration)
- **SSL Mode**: `prefer` (local) / `require` (cloud)
