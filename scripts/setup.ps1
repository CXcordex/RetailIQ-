# ============================================================================
# RetailIQ: scripts/setup.ps1 (Windows PowerShell)
# Usage   : .\scripts\setup.ps1 [-Profile small|large] [-Reset] [-WithPgAdmin]
# ============================================================================
param(
    [ValidateSet("small", "large")]
    [string]$Profile = "large",
    [switch]$Reset,
    [switch]$WithPgAdmin
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path ".env")) {
    Copy-Item ".env.example" ".env"
    Write-Host "[RetailIQ] Created .env from .env.example." -ForegroundColor Cyan
}

if ($Reset) {
    Write-Host "[RetailIQ] Resetting existing Docker containers and volumes..." -ForegroundColor Yellow
    docker compose down -v
}

$env:DATASET_PROFILE = $Profile
$composeArgs = @("compose")
if ($WithPgAdmin) {
    $composeArgs += @("--profile", "tools")
}
$composeArgs += @("up", "-d")

Write-Host "[RetailIQ] Starting PostgreSQL 17 (profile=$Profile)..." -ForegroundColor Cyan
& docker @composeArgs
if ($LASTEXITCODE -ne 0) {
    Write-Error "[RetailIQ] docker compose up failed. If port 5432 is already in use by local PostgreSQL, set POSTGRES_PORT=5433 in .env."
    exit 1
}

Write-Host "[RetailIQ] Waiting for PostgreSQL healthcheck & initialization..." -ForegroundColor Cyan
$maxWait = 120
$elapsed = 0
while ($elapsed -lt $maxWait) {
    $status = docker inspect --format "{{.State.Health.Status}}" retailiq-postgres 2>$null
    if ($status -eq "healthy") {
        Write-Host "[RetailIQ] PostgreSQL is healthy and initialized!" -ForegroundColor Green
        exit 0
    }
    Start-Sleep -Seconds 3
    $elapsed += 3
}

Write-Error "[RetailIQ] Timed out waiting for retailiq-postgres to become healthy."
exit 1
