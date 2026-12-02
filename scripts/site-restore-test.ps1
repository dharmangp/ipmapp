<#
.SYNOPSIS
  Tests a full backup → wipe → restore cycle on the DEV stack (never the site): seeds a firm with a project and a
  stored file, backs up, resets the dev database, restores, and checks everything came back. Exits 1 on any failure.
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'
$db = 'supabase_db_ipmapp'
$st = 'supabase_storage_ipmapp'
$failures = 0
function Test-Step([bool]$ok, [string]$name, [string]$detail = '') {
    if ($ok) { Write-Host "ok    $name" } else { Write-Host "FAIL  $name  $detail"; $script:failures++ }
}
function Invoke-DevSql([string]$q) {
    $ErrorActionPreference = 'Continue'
    $out = $q | docker exec -i $db psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { throw "dev sql failed: $($out -join "`n")" }
    return ($out -join "`n").Trim()
}
function Invoke-Script([string]$file, [string[]]$scriptArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $file) @scriptArgs 2>&1 | Out-String
    return @{ Code = $LASTEXITCODE; Out = $out }
}
function Reset-Dev {
    Push-Location $root
    try { $ErrorActionPreference = 'Continue'; npx supabase db reset 2>&1 | Out-Null } finally { Pop-Location }
}

$dest = Join-Path $env:TEMP "ipmapp-restore-test-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
New-Item -ItemType Directory $dest | Out-Null
try {
    Reset-Dev
    $firm = Invoke-DevSql @"
begin;
select tests.create_user('restore@x.in');
select tests.authenticate_as(tests.get_user_id('restore@x.in'));
select set_config('t.f', public.create_firm('Restore Drill', null)::text, false);
select public.create_project(current_setting('t.f')::uuid, 'Drill House', '{"start_date":"2026-12-01"}');
commit;
select current_setting('t.f');
"@
    $firm = ($firm -split "`n")[-1]
    $ErrorActionPreference = 'Continue'
    docker exec $st sh -c "mkdir -p /mnt/stub/stub/project-files/$firm && echo drill > /mnt/stub/stub/project-files/$firm/drill.txt" 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest, '-AllowSameDrive', '-DbContainer', $db, '-StorageContainer', $st)
    Test-Step ($r.Code -eq 0) 'the dev stack backs up' $r.Out
    $dump = (Get-ChildItem $dest -Filter 'ipmapp-*.dump' | Select-Object -First 1).FullName

    $r = Invoke-Script 'site-restore.ps1' @('-Dump', $dump, '-DbContainer', $db, '-StorageContainer', $st, '-Yes')
    Test-Step ($r.Code -ne 0 -and $r.Out -match 'already has') 'restore refuses a site that holds data' $r.Out

    Reset-Dev
    $ErrorActionPreference = 'Continue'
    docker exec $st rm -rf "/mnt/stub/stub/project-files/$firm" 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    $r = Invoke-Script 'site-restore.ps1' @('-Dump', $dump, '-DbContainer', $db, '-StorageContainer', $st, '-Yes')
    Test-Step ($r.Code -eq 0) 'restore into the emptied stack succeeds' $r.Out
    Test-Step ((Invoke-DevSql "select name from public.firms where id = '$firm'") -eq 'Restore Drill') 'the firm is back'
    Test-Step ((Invoke-DevSql "select count(*) from public.projects where firm_id = '$firm'") -eq '1') 'its project is back'
    Test-Step ((Invoke-DevSql "select count(*) from public.activities a join public.projects p on p.id = a.project_id where p.firm_id = '$firm'") -eq '29') 'with all 29 activities'
    Test-Step ((Invoke-DevSql "select count(*) from auth.users where email = 'restore@x.in'") -eq '1') 'the login is back'
    $ErrorActionPreference = 'Continue'
    $file = docker exec $st cat "/mnt/stub/stub/project-files/$firm/drill.txt" 2>&1
    $ErrorActionPreference = 'Stop'
    Test-Step ("$file".Trim() -eq 'drill') 'the stored file is back' "$file"
} catch {
    Write-Host "FAIL  $_"
    $failures++
} finally {
    Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue
    Reset-Dev
}

if ($failures -eq 0) { Write-Host 'RESTORE TEST PASSED'; exit 0 }
Write-Host "$failures RESTORE CHECK(S) FAILED"
exit 1
