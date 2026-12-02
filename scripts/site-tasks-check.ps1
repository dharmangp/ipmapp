<#
.SYNOPSIS
  Tests site-install-tasks.ps1 with -DryRun (nothing is registered): the planned tasks start the site at logon and
  back up daily to the chosen folder, and -Uninstall plans to remove both. With -Installed, checks the real tasks exist.
#>
param([switch]$Installed)
$ErrorActionPreference = 'Stop'
$failures = 0
function Test-Step([bool]$ok, [string]$name, [string]$detail = '') {
    if ($ok) { Write-Host "ok    $name" } else { Write-Host "FAIL  $name  $detail"; $script:failures++ }
}
$script = Join-Path $PSScriptRoot 'site-install-tasks.ps1'

if ($Installed) {
    $start = Get-ScheduledTask -TaskName 'IPMAPP site start' -ErrorAction SilentlyContinue
    $backup = Get-ScheduledTask -TaskName 'IPMAPP site backup' -ErrorAction SilentlyContinue
    Test-Step ($null -ne $start) 'the start task is registered'
    Test-Step ($null -ne $backup) 'the backup task is registered'
    Test-Step ($backup.Settings.WakeToRun -and $backup.Settings.StartWhenAvailable) 'the backup wakes the PC and catches up a missed run'
    Test-Step ([Environment]::GetEnvironmentVariable('IPMAPP_BACKUP_DIR', 'User') -ne $null) 'IPMAPP_BACKUP_DIR is set'
    Test-Step ($backup.Settings.RestartCount -ge 3 -and -not $backup.Settings.DisallowStartIfOnBatteries -and -not $backup.Settings.StopIfGoingOnBatteries) 'the backup retries and runs on battery'
    Test-Step ($null -ne (Get-NetFirewallRule -DisplayName 'IPMAPP site - block network access' -ErrorAction SilentlyContinue)) 'the firewall blocks the site ports from the network'
} else {
    $dir = $env:TEMP
    $before = @(Get-ScheduledTask -TaskName 'IPMAPP site*' -ErrorAction SilentlyContinue).Count
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -BackupDir $dir -At '21:30' -DryRun 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Test-Step ($code -eq 0) 'the dry run succeeds' $out
    Test-Step ($out -match "IPMAPP site start \| at logon \| .*site\.ps1`" start") 'it plans to start the site at logon' $out
    Test-Step ($out -match "IPMAPP site backup \| daily at 21:30, wake to run[^|]* \| .*site-backup\.ps1`" -Dest `"$([regex]::Escape($dir))`"") 'it plans a daily backup to the folder' $out
    Test-Step ($out -match "IPMAPP_BACKUP_DIR = $([regex]::Escape($dir))") 'it plans to set IPMAPP_BACKUP_DIR' $out
    Test-Step (@(Get-ScheduledTask -TaskName 'IPMAPP site*' -ErrorAction SilentlyContinue).Count -eq $before) 'a dry run registers nothing'
    Test-Step ($out -match 'retry 3 times' -and $out -match 'on battery') 'the backup is planned to retry and run on battery' $out
    Test-Step ($out -match 'block inbound TCP 55320-55329') 'it plans to block the site ports from the network' $out

    $driveRoot = "$env:SystemDrive\"
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -BackupDir $driveRoot -DryRun 2>&1 | Out-String
    $ErrorActionPreference = 'Stop'
    Test-Step ($out -match '-Dest "[A-Z]:\\."' -and $out -notmatch '\\" ') 'a drive-root folder is passed safely to the backup task' $out

    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -BackupDir (Join-Path $dir 'no\such\folder') -DryRun 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Test-Step ($code -ne 0) 'a missing backup folder is refused' $out

    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Uninstall -DryRun 2>&1 | Out-String
    $ErrorActionPreference = 'Stop'
    Test-Step ($out -match 'remove IPMAPP site start' -and $out -match 'remove IPMAPP site backup') 'uninstall plans to remove both tasks' $out
}

if ($failures -eq 0) { Write-Host 'TASK CHECKS PASSED'; exit 0 }
Write-Host "$failures TASK CHECK(S) FAILED"
exit 1
