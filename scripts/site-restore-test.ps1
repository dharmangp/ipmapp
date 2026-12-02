<#
.SYNOPSIS
  Tests backup and restore end to end on the DEV stack (never the site): seeds a firm with a project and a stored file,
  backs up, checks the guards (an emptied site, an empty files archive, a migration mismatch), resets the dev database,
  restores, checks everything came back, and that the restored site takes new writes and sign-ins. Exits 1 on failure.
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
function Invoke-Box([string[]]$a) { $ErrorActionPreference = 'Continue'; & docker @a 2>&1 | ForEach-Object { "$_" } }

$dest = Join-Path $env:TEMP "ipmapp-restore-test-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
New-Item -ItemType Directory $dest | Out-Null
$backup = @('-Dest', $dest, '-AllowSameDrive', '-DbContainer', $db, '-StorageContainer', $st)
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
    Invoke-Box @('exec', $st, 'sh', '-c', "mkdir -p /mnt/stub/stub/project-files/$firm && echo drill > /mnt/stub/stub/project-files/$firm/drill.txt") | Out-Null
    Invoke-DevSql "insert into storage.objects (bucket_id, name) values ('project-files', '$firm/drill.txt')" | Out-Null

    $r = Invoke-Script 'site-backup.ps1' $backup
    Test-Step ($r.Code -eq 0) 'the dev stack backs up' $r.Out
    $dump = (Get-ChildItem $dest -Filter 'ipmapp-*.dump' | Select-Object -First 1).FullName
    $tar = $dump -replace '\.dump$', '-storage.tar'

    Invoke-Box @('exec', $st, 'sh', '-c', 'mkdir -p /tmp/e && tar cf /tmp/empty.tar -C /tmp/e .') | Out-Null
    Invoke-Box @('cp', "${st}:/tmp/empty.tar", (Join-Path $dest 'empty.tar')) | Out-Null
    $r = Invoke-Script 'site-restore-check.ps1' @('-Dump', $dump, '-StorageTar', (Join-Path $dest 'empty.tar'), '-DbContainer', $db, '-StorageContainer', $st)
    Test-Step ($r.Code -ne 0) 'the restore check fails on an empty files archive' $r.Out

    $r = Invoke-Script 'site-restore.ps1' @('-Dump', $dump, '-DbContainer', $db, '-StorageContainer', $st, '-Yes')
    Test-Step ($r.Code -ne 0 -and $r.Out -match 'already has') 'restore refuses a site that holds data' $r.Out

    Reset-Dev
    Invoke-Box @('exec', $st, 'rm', '-rf', "/mnt/stub/stub/project-files/$firm") | Out-Null
    Start-Sleep -Seconds 61  # a new minute, so the next backup gets its own name
    $r = Invoke-Script 'site-backup.ps1' $backup
    Test-Step ($r.Code -ne 0 -and $r.Out -match '0 firms') 'a backup of a site whose firms vanished fails loudly' $r.Out
    Test-Step ((Test-Path $dump) -and @(Get-ChildItem $dest -Filter '*.suspect').Count -eq 2) 'and keeps the old backup, saving the new one as .suspect'

    Invoke-DevSql "insert into supabase_migrations.schema_migrations (version, name) values ('29990101000000', 'zz_extra')" | Out-Null
    $r = Invoke-Script 'site-restore.ps1' @('-Dump', $dump, '-DbContainer', $db, '-StorageContainer', $st, '-Yes')
    Test-Step ($r.Code -ne 0 -and $r.Out -match 'migrations') 'restore refuses a backup whose migrations differ from the site' $r.Out
    Invoke-DevSql "delete from supabase_migrations.schema_migrations where version = '29990101000000'" | Out-Null

    $r = Invoke-Script 'site-restore.ps1' @('-Dump', $dump, '-DbContainer', $db, '-StorageContainer', $st, '-Yes')
    Test-Step ($r.Code -eq 0) 'restore into the emptied stack succeeds' $r.Out
    Test-Step ((Invoke-DevSql "select name from public.firms where id = '$firm'") -eq 'Restore Drill') 'the firm is back'
    Test-Step ((Invoke-DevSql "select count(*) from public.projects where firm_id = '$firm'") -eq '1') 'its project is back'
    Test-Step ((Invoke-DevSql "select count(*) from public.activities a join public.projects p on p.id = a.project_id where p.firm_id = '$firm'") -eq '29') 'with all 29 activities'
    Test-Step ((Invoke-DevSql "select count(*) from auth.users where email = 'restore@x.in'") -eq '1') 'the login is back'
    $file = Invoke-Box @('exec', $st, 'cat', "/mnt/stub/stub/project-files/$firm/drill.txt")
    Test-Step ("$file".Trim() -eq 'drill') 'the stored file is back' "$file"

    # The restored site must take new writes: every write goes through the audit log's identity column.
    $write = Invoke-DevSql @"
begin;
select tests.authenticate_as(tests.get_user_id('restore@x.in'));
select public.create_project('$firm', 'After Restore', '{"start_date":"2026-12-05"}') is not null;
commit;
"@
    Test-Step ($write -match 't$') 'a new project can be created after the restore' $write
    Push-Location $root
    try { $ErrorActionPreference = 'Continue'; $status = (npx supabase status -o json 2>$null | Out-String); $ErrorActionPreference = 'Stop' } finally { Pop-Location }
    $anon = ($status.Substring($status.IndexOf('{'), $status.LastIndexOf('}') - $status.IndexOf('{') + 1) | ConvertFrom-Json).ANON_KEY
    try {
        $tok = Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:54321/auth/v1/token?grant_type=password' -Headers @{ apikey = $anon } `
            -ContentType 'application/json' -Body '{"email":"restore@x.in","password":"password123"}'
        Test-Step ([bool]$tok.access_token -and [bool]$tok.refresh_token) 'the restored login can sign in'
    } catch { Test-Step $false 'the restored login can sign in' "$_" }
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
