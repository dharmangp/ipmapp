<#
.SYNOPSIS
  Backs up the single-machine site: a database dump and the stored files (photos, bills, documents), checked by
  site-restore-check.ps1 before they get their final names. Only after a good backup are old backups removed, and the
  newest -KeepMin backups are always kept. Every run adds a line to backup.log in the backup folder and to
  %LOCALAPPDATA%\IPMAPP\backup.log (which exists even when the backup drive is missing). Exits 1 on any failure, and
  then deletes nothing.
.PARAMETER Dest
  The backup folder, ideally on another drive or a USB disk. Defaults to the IPMAPP_BACKUP_DIR environment variable.
.PARAMETER AllowSameDrive
  Allow a folder on the same drive as Docker's data. A backup there does not survive that drive failing.
.EXAMPLE
  ./scripts/site-backup.ps1 -Dest D:\IPMAPP-backups
#>
param(
    [string]$Dest = $env:IPMAPP_BACKUP_DIR,
    [int]$KeepDays = 30,
    [int]$KeepMin = 7,
    [int]$MinFreeMB = 500,
    [int]$WaitMinutes = 10,
    [switch]$AllowSameDrive,
    [string]$DbContainer = 'supabase_db_ipmapp-site',
    [string]$StorageContainer = 'supabase_storage_ipmapp-site'
)
$ErrorActionPreference = 'Stop'
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'
$tmp = "ipmapp-backup-$stamp-$([guid]::NewGuid().ToString('N').Substring(0, 6))"
$localLog = Join-Path $env:LOCALAPPDATA 'IPMAPP\backup.log'
$destLog = $null
$written = @()

function Write-Log([string]$line) {
    $text = "$(Get-Date -Format s) $line"
    Write-Host $text
    foreach ($f in $script:localLog, $script:destLog) {
        if (-not $f) { continue }
        try {
            New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
            Add-Content -Path $f -Value $text -Encoding utf8
        } catch { Write-Host "(could not write to $f)" }
    }
}
function Invoke-Docker([string[]]$dockerArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & docker @dockerArgs 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "docker $($dockerArgs[0]) failed: $out" }
    return $out
}
function Wait-Database {
    $ErrorActionPreference = 'Continue'
    $until = (Get-Date).AddMinutes($WaitMinutes)
    # At sign-in a missed backup starts while Docker Desktop is still starting.
    while ($true) {
        docker info *> $null
        if ($LASTEXITCODE -eq 0) { break }
        if ((Get-Date) -gt $until) { throw "Docker is not running after $WaitMinutes minutes." }
        Start-Sleep -Seconds 10
    }
    while ($true) {
        $h = docker inspect -f '{{.State.Health.Status}}' $DbContainer 2>$null
        if ($LASTEXITCODE -ne 0) { throw "The database container $DbContainer does not exist. Is the site set up?" }
        if ($h -eq 'healthy') { return }
        if ((Get-Date) -gt $until) { throw "The site database is not ready after $WaitMinutes minutes ($h)." }
        Start-Sleep -Seconds 10
    }
}
function Get-LastFirmCount {
    if (-not $destLog -or -not (Test-Path $destLog)) { return $null }
    $last = Get-Content $destLog | Where-Object { $_ -match ' ok .*firms=(\d+)' } | Select-Object -Last 1
    if ($last -and $last -match 'firms=(\d+)') { return [int]$Matches[1] }
    return $null
}

try {
    if (-not $Dest) { throw 'No backup folder. Pass -Dest or set IPMAPP_BACKUP_DIR.' }
    if (-not (Test-Path $Dest -PathType Container)) { throw "The backup folder $Dest does not exist (is the drive plugged in?)." }
    $Dest = (Resolve-Path $Dest).Path
    $destLog = Join-Path $Dest 'backup.log'
    # Docker Desktop keeps its data under LOCALAPPDATA by default; a backup on that drive dies with it.
    $dockerDrive = Split-Path $env:LOCALAPPDATA -Qualifier
    if (-not $AllowSameDrive -and (Split-Path $Dest -Qualifier) -eq $dockerDrive) {
        throw "The backup folder is on the same drive as Docker's data ($dockerDrive). Use another drive, or pass -AllowSameDrive."
    }
    # Room for this backup: twice the last one, and at least -MinFreeMB.
    $lastSize = (Get-ChildItem $Dest -File | Where-Object { $_.Name -match '^ipmapp-\d{8}-\d{4}(-storage\.tar|\.dump)$' } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 2 | Measure-Object Length -Sum).Sum
    $needMB = [math]::Max($MinFreeMB, [math]::Ceiling(2 * $lastSize / 1MB))
    $freeMB = [math]::Floor((Get-PSDrive -Name (Split-Path $Dest -Qualifier).TrimEnd(':')).Free / 1MB)
    if ($freeMB -lt $needMB) { throw "Not enough free space on the backup drive: $freeMB MB free, $needMB MB needed. Old backups are kept; free some space or use a bigger drive." }

    Wait-Database
    $dump = Join-Path $Dest "ipmapp-$stamp.dump"
    $tar = Join-Path $Dest "ipmapp-$stamp-storage.tar"
    $partDump = "$dump.partial"
    $partTar = "$tar.partial"
    $written = @($partDump, $partTar)
    Invoke-Docker @('exec', $DbContainer, 'pg_dump', '-U', 'postgres', '-Fc', '-d', 'postgres', '-f', "/tmp/$tmp.dump") | Out-Null
    try { Invoke-Docker @('cp', "${DbContainer}:/tmp/$tmp.dump", $partDump) | Out-Null }
    finally { $ErrorActionPreference = 'Continue'; docker exec $DbContainer rm -f "/tmp/$tmp.dump" 2>&1 | Out-Null; $ErrorActionPreference = 'Stop' }
    Invoke-Docker @('exec', $StorageContainer, 'tar', 'cf', "/tmp/$tmp.tar", '-C', '/mnt', '.') | Out-Null
    try { Invoke-Docker @('cp', "${StorageContainer}:/tmp/$tmp.tar", $partTar) | Out-Null }
    finally { $ErrorActionPreference = 'Continue'; docker exec $StorageContainer rm -f "/tmp/$tmp.tar" 2>&1 | Out-Null; $ErrorActionPreference = 'Stop' }

    $ErrorActionPreference = 'Continue'
    $check = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'site-restore-check.ps1') `
        -Dump $partDump -StorageTar $partTar -DbContainer $DbContainer -StorageContainer $StorageContainer 2>&1 | Out-String
    $checkCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($checkCode -ne 0) { throw "The new backup failed its restore check; old backups are kept.`n$check" }
    $counts = if ($check -match 'counts: (.+)') { $Matches[1].Trim() } else { '' }

    Move-Item $partDump $dump
    Move-Item $partTar $tar
    $written = @()

    # A site whose firms vanished (a lost Docker volume recreated empty) must not rotate its real backups away.
    $prev = Get-LastFirmCount
    $now = if ($counts -match 'firms=(\d+)') { [int]$Matches[1] } else { 0 }
    if ($prev -and $prev -gt 0 -and $now -eq 0) {
        Rename-Item $dump "$dump.suspect"
        Rename-Item $tar "$tar.suspect"
        throw "The site has 0 firms but the last backup had $prev. Old backups are kept; this run is saved as .suspect. Check the site before anything else."
    }

    # Rotate: keep the newest -KeepMin backups whatever their age, then remove the rest older than -KeepDays.
    $cutoff = (Get-Date).AddDays(-$KeepDays)
    $dumps = @(Get-ChildItem $Dest -File | Where-Object { $_.Name -match '^ipmapp-\d{8}-\d{4}\.dump$' } | Sort-Object LastWriteTime -Descending)
    $removed = 0
    foreach ($d in ($dumps | Select-Object -Skip $KeepMin | Where-Object { $_.LastWriteTime -lt $cutoff })) {
        Remove-Item $d.FullName
        Remove-Item ($d.FullName -replace '\.dump$', '-storage.tar') -ErrorAction SilentlyContinue
        $removed++
    }
    Write-Log "ok $(Split-Path $dump -Leaf) $([math]::Round((Get-Item $dump).Length / 1MB, 1)) MB, files $([math]::Round((Get-Item $tar).Length / 1MB, 1)) MB, removed $removed old; $counts"
    exit 0
} catch {
    foreach ($f in $written) { Remove-Item $f -ErrorAction SilentlyContinue }
    Write-Log "FAILED $($_.Exception.Message) (folder: $Dest)"
    exit 1
}
