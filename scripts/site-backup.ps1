<#
.SYNOPSIS
  Backs up the single-machine site: a database dump and the stored files (photos, bills, documents), checked by
  site-restore-check.ps1. Only after a good backup are backups older than -KeepDays removed. Every run adds a line to
  backup.log in the backup folder. Exits 1 on any failure, and then deletes nothing.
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
    [switch]$AllowSameDrive,
    [string]$DbContainer = 'supabase_db_ipmapp-site',
    [string]$StorageContainer = 'supabase_storage_ipmapp-site'
)
$ErrorActionPreference = 'Stop'
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'
$stamp = Get-Date -Format 'yyyyMMdd-HHmm'
$log = $null

function Write-Log([string]$line) {
    $text = "$(Get-Date -Format s) $line"
    Write-Host $text
    if ($script:log) { Add-Content -Path $script:log -Value $text -Encoding utf8 }
}
function Invoke-Docker([string[]]$dockerArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & docker @dockerArgs 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "docker $($dockerArgs[0]) failed: $out" }
    return $out
}

try {
    if (-not $Dest) { throw 'No backup folder. Pass -Dest or set IPMAPP_BACKUP_DIR.' }
    if (-not (Test-Path $Dest -PathType Container)) { throw "The backup folder $Dest does not exist (is the drive plugged in?)." }
    $Dest = (Resolve-Path $Dest).Path
    $log = Join-Path $Dest 'backup.log'
    # Docker Desktop keeps its data under LOCALAPPDATA by default; a backup on that drive dies with it.
    $dockerDrive = Split-Path $env:LOCALAPPDATA -Qualifier
    if (-not $AllowSameDrive -and (Split-Path $Dest -Qualifier) -eq $dockerDrive) {
        throw "The backup folder is on the same drive as Docker's data ($dockerDrive). Use another drive, or pass -AllowSameDrive."
    }

    $dump = Join-Path $Dest "ipmapp-$stamp.dump"
    $tar = Join-Path $Dest "ipmapp-$stamp-storage.tar"
    Invoke-Docker @('exec', $DbContainer, 'pg_dump', '-U', 'postgres', '-Fc', '-d', 'postgres', '-f', '/tmp/ipmapp-backup.dump') | Out-Null
    Invoke-Docker @('cp', "${DbContainer}:/tmp/ipmapp-backup.dump", $dump) | Out-Null
    Invoke-Docker @('exec', $DbContainer, 'rm', '-f', '/tmp/ipmapp-backup.dump') | Out-Null
    Invoke-Docker @('exec', $StorageContainer, 'tar', 'cf', '/tmp/ipmapp-storage.tar', '-C', '/mnt', '.') | Out-Null
    Invoke-Docker @('cp', "${StorageContainer}:/tmp/ipmapp-storage.tar", $tar) | Out-Null
    Invoke-Docker @('exec', $StorageContainer, 'rm', '-f', '/tmp/ipmapp-storage.tar') | Out-Null

    $ErrorActionPreference = 'Continue'
    $check = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'site-restore-check.ps1') -Dump $dump -DbContainer $DbContainer 2>&1 | Out-String
    $checkCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($checkCode -ne 0) { throw "The new backup failed its restore check; old backups are kept.`n$check" }

    # Only now, with a checked backup in hand, rotate old ones out.
    $cutoff = (Get-Date).AddDays(-$KeepDays)
    $removed = 0
    Get-ChildItem $Dest -File | Where-Object { $_.Name -like 'ipmapp-*' -and $_.LastWriteTime -lt $cutoff } | ForEach-Object {
        Remove-Item $_.FullName
        $removed++
    }
    Write-Log "ok $(Split-Path $dump -Leaf) $([math]::Round((Get-Item $dump).Length / 1MB, 1)) MB, files $([math]::Round((Get-Item $tar).Length / 1MB, 1)) MB, removed $removed old; $(($check -split "`n" | Where-Object { $_ -match 'rows' }) -join ' ')"
    exit 0
} catch {
    Write-Log "FAILED $($_.Exception.Message)"
    exit 1
}
