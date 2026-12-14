# ============================================================================
# RetailIQ: scripts/run_tests.ps1 (Windows PowerShell)
# Usage   : .\scripts\run_tests.ps1
# ============================================================================
$ErrorActionPreference = "Stop"

$DbUser = if ($env:POSTGRES_USER) { $env:POSTGRES_USER } else { "retailiq_owner" }
$DbName = if ($env:POSTGRES_DB)   { $env:POSTGRES_DB }   else { "retailiq" }

$TestFiles = @(
    "tests/schema_tests.sql",
    "tests/data_integrity_tests.sql",
    "tests/function_tests.sql",
    "tests/procedure_tests.sql",
    "tests/trigger_tests.sql",
    "tests/analytics_tests.sql",
    "tests/security_tests.sql"
)

foreach ($file in $TestFiles) {
    Write-Host "`n[RetailIQ Test] Running $file..." -ForegroundColor Cyan
    Get-Content $file -Raw | docker exec -i retailiq-postgres psql -v ON_ERROR_STOP=1 -U $DbUser -d $DbName
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[RetailIQ Test] FAILED: $file"
        exit 1
    }
}

Write-Host "`n[RetailIQ Test] ALL 7 TEST SUITES PASSED!" -ForegroundColor Green
