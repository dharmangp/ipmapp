<#
.SYNOPSIS
  Checks the single-machine "site" stack: it answers, has every migration, keeps its data across a stop/start and
  across a dev-stack `db reset`, and has its scheduled jobs and vault secrets. Exits 1 on any failure.
.EXAMPLE
  ./scripts/site-check.ps1          # full check (restarts the site and resets the DEV stack)
  ./scripts/site-check.ps1 -Quick   # no restart, no dev reset
#>
param([switch]$Quick)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'
$db = 'supabase_db_ipmapp-site'
$failures = 0

function Test-Step([bool]$ok, [string]$name, [string]$detail = '') {
    if ($ok) { Write-Host "ok    $name" } else { Write-Host "FAIL  $name  $detail"; $script:failures++ }
}
function Invoke-SiteSql([string]$q) {
    $out = docker exec -i $db psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $q 2>&1
    if ($LASTEXITCODE -ne 0) { throw "site sql failed: $out" }
    return ("$out").Trim()
}

try {
    $ErrorActionPreference = 'Continue'
    $health = docker inspect -f '{{.State.Health.Status}}' $db 2>$null
    $ErrorActionPreference = 'Stop'
    Test-Step ($health -eq 'healthy') 'the site database is running' "$health"
    if ($health -ne 'healthy') { throw 'site stack is not running' }

    try { $code = (Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:55321/auth/v1/health' -TimeoutSec 10).StatusCode }
    catch { $code = [int]$_.Exception.Response.StatusCode }
    Test-Step ($code -eq 200 -or $code -eq 401) 'the site API answers on 55321' "$code"

    $repo = (Get-ChildItem (Join-Path $root 'supabase\migrations') -Filter *.sql).Count
    $applied = [int](Invoke-SiteSql 'select count(*) from supabase_migrations.schema_migrations')
    Test-Step ($applied -eq $repo) 'every migration is applied on the site' "repo $repo, site $applied"

    $jobs = [int](Invoke-SiteSql "select count(*) from cron.job where jobname in ('close-missed-punchouts','raise-alerts','send-emails','scheduled-reports')")
    Test-Step ($jobs -eq 4) 'the scheduled jobs exist' "$jobs"
    $secrets = [int](Invoke-SiteSql "select count(*) from vault.decrypted_secrets where name in ('functions_url','service_role_key') and decrypted_secret <> ''")
    Test-Step ($secrets -eq 2) 'the vault holds the jobs'' secrets' "$secrets"

    if (-not $Quick) {
        $marker = [guid]::NewGuid().ToString()
        Invoke-SiteSql "create table if not exists public.zz_site_check (v text primary key); insert into public.zz_site_check values ('$marker')" | Out-Null

        & (Join-Path $PSScriptRoot 'site.ps1') stop | Out-Null
        & (Join-Path $PSScriptRoot 'site.ps1') start | Out-Null
        $after = Invoke-SiteSql "select count(*) from public.zz_site_check where v = '$marker'"
        Test-Step ($after -eq '1') 'data survives a stop and start' "$after"

        Push-Location $root
        try {
            $ErrorActionPreference = 'Continue'
            npx supabase db reset 2>&1 | Out-Null
            $ErrorActionPreference = 'Stop'
        } finally { Pop-Location }
        $after = Invoke-SiteSql "select count(*) from public.zz_site_check where v = '$marker'"
        Test-Step ($after -eq '1') 'a dev-stack db reset leaves the site untouched' "$after"

        Invoke-SiteSql 'drop table public.zz_site_check' | Out-Null
    }
} catch {
    Write-Host "FAIL  $_"
    $failures++
}

if ($failures -eq 0) { Write-Host 'SITE CHECKS PASSED'; exit 0 }
Write-Host "$failures SITE CHECK(S) FAILED"
exit 1
