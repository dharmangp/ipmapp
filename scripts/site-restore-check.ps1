<#
.SYNOPSIS
  Checks that a site backup can be read back, without touching the live database:
    - every block of the dump decodes (pg_restore to /dev/null), so a damaged or cut dump fails;
    - the key tables' rows come out of it, compared with the live site;
    - the stored-files archive (when given) lists at least as many files as the live site's storage records.
  Prints "counts: firms=N projects=N memberships=N". Exits 1 on any failure.
.EXAMPLE
  ./scripts/site-restore-check.ps1 -Dump D:\IPMAPP-backups\ipmapp-20261202-2200.dump
#>
param(
    [Parameter(Mandatory)][string]$Dump,
    [string]$StorageTar,
    [string]$DbContainer = 'supabase_db_ipmapp-site',
    [string]$StorageContainer = 'supabase_storage_ipmapp-site'
)
$ErrorActionPreference = 'Stop'
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'
$tables = [ordered]@{ firms = 'firms'; projects = 'projects'; memberships = 'firm_memberships' }
$inBox = "/tmp/ipmapp-restore-check-$([guid]::NewGuid().ToString('N').Substring(0, 6)).dump"

function Invoke-Docker([string[]]$dockerArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & docker @dockerArgs 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { throw "docker $($dockerArgs[0..1] -join ' ') failed: $($out -join "`n")" }
    return $out
}
function Get-Live([string]$q) {
    return [int]((Invoke-Docker @('exec', $DbContainer, 'psql', '-U', 'postgres', '-d', 'postgres', '-At', '-c', $q)) -join '').Trim()
}

try {
    if (-not (Test-Path $Dump -PathType Leaf)) { throw "No dump at $Dump" }
    Invoke-Docker @('cp', (Resolve-Path $Dump).Path, "${DbContainer}:$inBox") | Out-Null
    try {
        # Decode every block: a cut or damaged archive fails here, wherever the damage is.
        Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-f', '/dev/null', $inBox) | Out-Null
        $counts = @()
        foreach ($k in $tables.Keys) {
            $t = $tables[$k]
            $sql = Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-a', '-n', 'public', '-t', $t, '-f', '-', $inBox)
            $inCopy = $false
            $rows = 0
            foreach ($line in $sql) {
                if ($line -like 'COPY public.*') { $inCopy = $true; continue }
                if ($line -eq '\.') { $inCopy = $false; continue }
                if ($inCopy) { $rows++ }
            }
            $live = Get-Live "select count(*) from public.$t"
            Write-Host "$t rows: backup $rows, live $live"
            if ($live -gt 0 -and $rows -eq 0) { throw "The dump has no $t rows but the live site has $live." }
            $counts += "$k=$rows"
        }
    } finally {
        $ErrorActionPreference = 'Continue'
        docker exec $DbContainer rm -f $inBox 2>&1 | Out-Null
        $ErrorActionPreference = 'Stop'
    }

    if ($StorageTar) {
        if (-not (Test-Path $StorageTar -PathType Leaf)) { throw "No files archive at $StorageTar" }
        $box = "/tmp/ipmapp-restore-check-$([guid]::NewGuid().ToString('N').Substring(0, 6)).tar"
        Invoke-Docker @('cp', (Resolve-Path $StorageTar).Path, "${StorageContainer}:$box") | Out-Null
        try {
            $files = @(Invoke-Docker @('exec', $StorageContainer, 'tar', 'tf', $box) | Where-Object { $_ -and -not $_.EndsWith('/') }).Count
        } finally {
            $ErrorActionPreference = 'Continue'
            docker exec $StorageContainer rm -f $box 2>&1 | Out-Null
            $ErrorActionPreference = 'Stop'
        }
        $objects = Get-Live 'select count(*) from storage.objects'
        Write-Host "stored files: archive $files, live records $objects"
        if ($files -lt $objects) { throw "The files archive has $files files but the site records $objects stored files." }
        $counts += "files=$files"
    }
    Write-Host "counts: $($counts -join ' ')"
    Write-Host 'RESTORE CHECK PASSED'
    exit 0
} catch {
    Write-Host "RESTORE CHECK FAILED: $($_.Exception.Message)"
    exit 1
}
