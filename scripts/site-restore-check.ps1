<#
.SYNOPSIS
  Checks that a site database dump can be read back: its table of contents is intact, and the key tables' rows come
  out of it. Compares the row counts with the live site. Never touches the live database. Exits 1 on any failure.
.EXAMPLE
  ./scripts/site-restore-check.ps1 -Dump D:\IPMAPP-backups\ipmapp-20261202-2200.dump
#>
param(
    [Parameter(Mandatory)][string]$Dump,
    [string]$DbContainer = 'supabase_db_ipmapp-site'
)
$ErrorActionPreference = 'Stop'
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'
$tables = 'firms', 'firm_memberships', 'projects'
$inBox = '/tmp/ipmapp-restore-check.dump'

function Invoke-Docker([string[]]$dockerArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & docker @dockerArgs 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { throw "docker $($dockerArgs[0..1] -join ' ') failed: $($out -join "`n")" }
    return $out
}

try {
    if (-not (Test-Path $Dump -PathType Leaf)) { throw "No dump at $Dump" }
    Invoke-Docker @('cp', (Resolve-Path $Dump).Path, "${DbContainer}:$inBox") | Out-Null
    try {
        $toc = Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-l', $inBox)
        if (-not ($toc | Where-Object { $_ -match 'TABLE DATA public firms ' })) { throw 'The dump has no data for public.firms.' }
        foreach ($t in $tables) {
            # The table's rows as COPY text; a damaged archive fails here.
            $sql = Invoke-Docker @('exec', $DbContainer, 'pg_restore', '-a', '-n', 'public', '-t', $t, '-f', '-', $inBox)
            $inCopy = $false
            $rows = 0
            foreach ($line in $sql) {
                if ($line -like 'COPY public.*') { $inCopy = $true; continue }
                if ($line -eq '\.') { $inCopy = $false; continue }
                if ($inCopy) { $rows++ }
            }
            $live = [int]((Invoke-Docker @('exec', $DbContainer, 'psql', '-U', 'postgres', '-d', 'postgres', '-At', '-c', "select count(*) from public.$t")) -join '').Trim()
            Write-Host "$t rows: backup $rows, live $live"
            if ($live -gt 0 -and $rows -eq 0) { throw "The dump has no $t rows but the live site has $live." }
        }
    } finally {
        $ErrorActionPreference = 'Continue'
        docker exec $DbContainer rm -f $inBox 2>&1 | Out-Null
    }
    Write-Host 'RESTORE CHECK PASSED'
    exit 0
} catch {
    Write-Host "RESTORE CHECK FAILED: $($_.Exception.Message)"
    exit 1
}
