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
$inBox = "/tmp/ipmapp-restore-$([guid]::NewGuid().ToString('N').Substring(0, 6))"
Invoke-Docker @('cp', (Resolve-Path $Dump).Path, "${DbContainer}:$inBox.dump") | Out-Null
try {
    # The backup must come from the same schema as this site: same migrations, in the same order.
    $sql = Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-a', '-n', 'supabase_migrations', '-t', 'schema_migrations', '-f', '-', "$inBox.dump")
    $inCopy = $false
    $dumpVersions = @(foreach ($line in $sql) {
        if ($line -like 'COPY supabase_migrations.*') { $inCopy = $true; continue }
        if ($line -eq '\.') { $inCopy = $false; continue }
        if ($inCopy) { ($line -split "`t")[0] }
    }) | Sort-Object
    $siteVersions = @((Invoke-Sql 'select version from supabase_migrations.schema_migrations order by version') -split "`n") | Where-Object { $_ } | Sort-Object
    if (($dumpVersions -join ',') -ne ($siteVersions -join ',')) {
        $missing = @($dumpVersions | Where-Object { $_ -notin $siteVersions })
        $extra = @($siteVersions | Where-Object { $_ -notin $dumpVersions })
        throw "The backup's migrations ($($dumpVersions.Count)) differ from this site's ($($siteVersions.Count)). Only in the backup: $($missing -join ', '). Only in the site: $($extra -join ', '). Set the site up from the repo version the backup was made with (git checkout that version, then ./scripts/site.ps1 update -AllowBranch), restore, then update. Nothing was changed."
    }

    if (-not $Yes) {
        Write-Host "Restore $Dump into $DbContainer (empty)."
        if ((Read-Host 'Type RESTORE to continue') -ne 'RESTORE') { Write-Host 'Cancelled.'; exit 1 }
    }

    # Restore the data and ID counters of the app's tables (public), logins (auth) and file records (storage), but not
    # the schemas' own migration history, which the fresh site already has. Each table is emptied first, because a
    # fresh site holds rows its migrations seeded (plans, permissions, the file bucket). Emptying and loading run as one
    # transaction, so a failed restore leaves the site exactly as it was.
    $toc = Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-l', "$inBox.dump")
    $keep = @($toc | Where-Object {
        $_ -match '^\d+; \d+ \d+ (TABLE DATA|SEQUENCE SET) (public|auth|storage) (\S+) ' -and $Matches[3] -notin @('schema_migrations', 'migrations')
    })
    $tables = @($keep | ForEach-Object { if ($_ -match 'TABLE DATA (\S+) (\S+) ') { "$($Matches[1]).""$($Matches[2])""" } })
    if ($tables.Count -eq 0) { throw 'The dump has no table data to restore.' }
    ($keep -join "`n") | docker exec -i $DbContainer sh -c "cat > $inBox.list"
    "truncate $($tables -join ', ') cascade;" | docker exec -i $DbContainer sh -c "cat > $inBox.pre.sql"
    Invoke-Docker @('exec', $DbContainer, 'pg_restore', '--data-only', '--disable-triggers', '-L', "$inBox.list", '-f', "$inBox.data.sql", "$inBox.dump") | Out-Null
    Invoke-Docker @('exec', $DbContainer, 'sh', '-c', "cat $inBox.pre.sql $inBox.data.sql > $inBox.all.sql") | Out-Null
    Invoke-Docker @('exec', $DbContainer, 'psql', '-U', 'supabase_admin', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1', '--single-transaction', '-q',
        '-f', "$inBox.all.sql") | Out-Null
} finally {
    Invoke-Docker @('exec', $DbContainer, 'sh', '-c', "rm -f $inBox.dump $inBox.list $inBox.pre.sql $inBox.data.sql $inBox.all.sql") -AllowErrors | Out-Null
}

if (Test-Path $StorageTar -PathType Leaf) {
    Invoke-Docker @('cp', (Resolve-Path $StorageTar).Path, "${StorageContainer}:/tmp/ipmapp-storage.tar") | Out-Null
    Invoke-Docker @('exec', $StorageContainer, 'tar', 'xf', '/tmp/ipmapp-storage.tar', '-C', '/mnt') | Out-Null
    Invoke-Docker @('exec', $StorageContainer, 'rm', '-f', '/tmp/ipmapp-storage.tar') | Out-Null
} else {
    Write-Host "No stored-files backup at $StorageTar; photos and documents were not restored."
}
Write-Host "Restored: $(Invoke-Sql 'select count(*) from public.firms') firm(s), $(Invoke-Sql 'select count(*) from public.projects') project(s)."
