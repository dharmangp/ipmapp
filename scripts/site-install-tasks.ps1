<#
.SYNOPSIS
  Registers two Windows scheduled tasks for the single-machine site, after you type Y:
    "IPMAPP site start"   at your logon, starts the site stack (scripts\site.ps1 start)
    "IPMAPP site backup"  daily at -At, backs up to -BackupDir (scripts\site-backup.ps1); wakes the PC, and runs a
                          missed backup as soon as it can
  It also sets the user environment variable IPMAPP_BACKUP_DIR. Docker Desktop must start at sign-in too: turn on
  Docker Desktop > Settings > General > "Start Docker Desktop when you sign in" (this script does not change it).
  The tasks run as you, while you are signed in.
.EXAMPLE
  ./scripts/site-install-tasks.ps1 -BackupDir D:\IPMAPP-backups
  ./scripts/site-install-tasks.ps1 -Uninstall
#>
param(
    [string]$BackupDir,
    [string]$At = '22:00',
    [switch]$Uninstall,
    [switch]$DryRun,
    [switch]$Yes  # skip the typed confirmation (when you have already confirmed, e.g. from a script)
)
$ErrorActionPreference = 'Stop'
$scripts = $PSScriptRoot
$names = 'IPMAPP site start', 'IPMAPP site backup'
$fwName = 'IPMAPP site - block network access'
$fwCmd = "New-NetFirewallRule -DisplayName '$fwName' -Direction Inbound -Protocol TCP -LocalPort 55320-55329 -Action Block -Profile Any"
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$ps = 'powershell.exe'

if ($Uninstall) {
    foreach ($n in $names) { Write-Host "remove $n" }
    Write-Host "remove the firewall rule '$fwName'"
    if ($DryRun) { exit 0 }
    if (-not $Yes -and (Read-Host 'Type Y to remove these tasks') -ne 'Y') { Write-Host 'Cancelled.'; exit 1 }
    foreach ($n in $names) { Unregister-ScheduledTask -TaskName $n -Confirm:$false -ErrorAction SilentlyContinue }
    if ($isAdmin) { Remove-NetFirewallRule -DisplayName $fwName -ErrorAction SilentlyContinue }
    else { Write-Host "To remove the firewall rule, run as administrator: Remove-NetFirewallRule -DisplayName '$fwName'" }
    Write-Host 'Removed.'
    exit 0
}

if (-not $BackupDir -or -not (Test-Path $BackupDir -PathType Container)) {
    Write-Host "The backup folder '$BackupDir' does not exist. Create it (ideally on another drive) and run again."
    exit 1
}
$BackupDir = (Resolve-Path $BackupDir).Path
# A path ending in \ (a drive root such as D:\) would end the task's quoted argument with \", which Windows reads as an
# escaped quote; D:\. names the same folder safely.
$destArg = if ($BackupDir.EndsWith('\')) { "$BackupDir." } else { $BackupDir }
$time = [datetime]::ParseExact($At, 'HH:mm', $null)
$startArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$scripts\site.ps1`" start"
$backupArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$scripts\site-backup.ps1`" -Dest `"$destArg`""

Write-Host 'This will register:'
Write-Host "  IPMAPP site start | at logon | $ps $startArgs"
Write-Host "  IPMAPP site backup | daily at $At, wake to run, retry 3 times every 10 min, runs on battery | $ps $backupArgs"
Write-Host "  and set IPMAPP_BACKUP_DIR = $BackupDir (user environment)"
Write-Host "  and block inbound TCP 55320-55329 from the network (firewall rule '$fwName'; the app on this PC still connects)"
if ((Split-Path $BackupDir -Qualifier) -eq (Split-Path $env:LOCALAPPDATA -Qualifier)) {
    Write-Host "  WARNING: $BackupDir is on the same drive as Docker's data; the nightly backup will refuse it. Pick another drive."
}
Write-Host 'Also turn on Docker Desktop > Settings > General > "Start Docker Desktop when you sign in".'
if ($DryRun) { exit 0 }
if (-not $Yes -and (Read-Host 'Type Y to register these tasks') -ne 'Y') { Write-Host 'Cancelled.'; exit 1 }

$user = "$env:USERDOMAIN\$env:USERNAME"
Register-ScheduledTask -TaskName $names[0] -Force -Description 'Starts the IPMAPP site database (Supabase) at logon.' `
    -Action (New-ScheduledTaskAction -Execute $ps -Argument $startArgs) `
    -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $user) `
    -Settings (New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 30)) | Out-Null
Register-ScheduledTask -TaskName $names[1] -Force -Description 'Backs up the IPMAPP site database and files.' `
    -Action (New-ScheduledTaskAction -Execute $ps -Argument $backupArgs) `
    -Trigger (New-ScheduledTaskTrigger -Daily -At $time) `
    -Settings (New-ScheduledTaskSettingsSet -StartWhenAvailable -WakeToRun -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 10) -ExecutionTimeLimit (New-TimeSpan -Hours 2)) | Out-Null
[Environment]::SetEnvironmentVariable('IPMAPP_BACKUP_DIR', $BackupDir, 'User')
# The site's database, API and Studio use well-known local passwords; keep them off the network.
if ($isAdmin) {
    if (-not (Get-NetFirewallRule -DisplayName $fwName -ErrorAction SilentlyContinue)) { Invoke-Expression $fwCmd | Out-Null }
} else {
    Write-Host 'The firewall rule needs administrator rights. In an administrator PowerShell, run:'
    Write-Host "  $fwCmd"
}
Write-Host 'Registered. Check with: ./scripts/site-tasks-check.ps1 -Installed'
