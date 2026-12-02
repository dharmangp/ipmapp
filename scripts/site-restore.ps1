<#
.SYNOPSIS
  Restores a site backup (database dump and stored files) into an EMPTY site, for example on a new or repaired PC
  after `./scripts/site.ps1 update` has set up a fresh site. It loads data only (the migrations have already made the
  tables) and refuses when the site already holds firms or logins, so it can never overwrite real data. Run it by hand only.
.EXAMPLE
  ./scripts/site-restore.ps1 -Dump D:\IPMAPP-backups\ipmapp-20261202-2200.dump
#>
param(
    [Parameter(Mandatory)][string]$Dump,
    [string]$StorageTar = ($Dump -replace '\.dump$', '-storage.tar'),
    [string]$DbContainer = 'supabase_db_ipmapp-site',
    [string]$StorageContainer = 'supabase_storage_ipmapp-site',
    [switch]$Yes
)
$ErrorActionPreference = 'Stop'
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'

function Invoke-Docker([string[]]$dockerArgs, [switch]$AllowErrors) {
    $ErrorActionPreference = 'Continue'
    $out = & docker @dockerArgs 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0 -and -not $AllowErrors) { throw "docker $($dockerArgs[0..1] -join ' ') failed: $($out -join "`n")" }
    return $out
}
function Invoke-Sql([string]$q) {
    return ((Invoke-Docker @('exec', $DbContainer, 'psql', '-U', 'postgres', '-d', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1', '-c', $q)) -join "`n").Trim()
}

if (-not (Test-Path $Dump -PathType Leaf)) { throw "No dump at $Dump" }
$firms = [int](Invoke-Sql 'select count(*) from public.firms')
$users = [int](Invoke-Sql 'select count(*) from auth.users')
if ($firms -gt 0 -or $users -gt 0) {
    throw "This site already has $firms firm(s) and $users login(s). Restore only into an empty site (a fresh ./scripts/site.ps1 update); nothing was changed."
}
if (-not $Yes) {
    Write-Host "Restore $Dump into $DbContainer (empty)."
    if ((Read-Host 'Type RESTORE to continue') -ne 'RESTORE') { Write-Host 'Cancelled.'; exit 1 }
}

$inBox = '/tmp/ipmapp-restore.dump'
Invoke-Docker @('cp', (Resolve-Path $Dump).Path, "${DbContainer}:$inBox") | Out-Null
try {
    # Restore the data of the app's tables (public), logins (auth) and file records (storage), but not the schemas'
    # own migration history, which the fresh site already has. Each table is emptied first: a fresh site holds rows
    # its migrations seeded (plans, permissions, the file bucket). That is safe because the site has no firms.
    $toc = Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-l', $inBox)
    $keep = @($toc | Where-Object {
        $_ -match '^\d+; \d+ \d+ TABLE DATA (public|auth|storage) (\S+) ' -and $Matches[2] -notin @('schema_migrations', 'migrations')
    })
    if ($keep.Count -eq 0) { throw 'The dump has no table data to restore.' }
    $tables = $keep | ForEach-Object { if ($_ -match 'TABLE DATA (\S+) (\S+) ') { "$($Matches[1]).""$($Matches[2])""" } }
    ($keep -join "`n") | docker exec -i $DbContainer sh -c 'cat > /tmp/ipmapp-restore.list'
    Invoke-Docker @('exec', $DbContainer, 'psql', '-U', 'supabase_admin', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1', '-q', '-c',
        "truncate $($tables -join ', ') cascade") | Out-Null
    $out = Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-U', 'supabase_admin', '-d', 'postgres', '--data-only', '--disable-triggers',
        '-L', '/tmp/ipmapp-restore.list', $inBox) -AllowErrors
    $errors = @($out | Where-Object { $_ -match 'error:' })
    if ($errors.Count -gt 0) { throw "pg_restore reported errors:`n$($errors -join "`n")" }
} finally {
    Invoke-Docker @('exec', $DbContainer, 'rm', '-f', $inBox, '/tmp/ipmapp-restore.list') -AllowErrors | Out-Null
}

if (Test-Path $StorageTar -PathType Leaf) {
    Invoke-Docker @('cp', (Resolve-Path $StorageTar).Path, "${StorageContainer}:/tmp/ipmapp-storage.tar") | Out-Null
    Invoke-Docker @('exec', $StorageContainer, 'tar', 'xf', '/tmp/ipmapp-storage.tar', '-C', '/mnt') | Out-Null
    Invoke-Docker @('exec', $StorageContainer, 'rm', '-f', '/tmp/ipmapp-storage.tar') | Out-Null
} else {
    Write-Host "No stored-files backup at $StorageTar; photos and documents were not restored."
}
Write-Host "Restored: $(Invoke-Sql 'select count(*) from public.firms') firm(s), $(Invoke-Sql 'select count(*) from public.projects') project(s)."
