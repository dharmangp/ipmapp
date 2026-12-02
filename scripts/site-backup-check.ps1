<#
.SYNOPSIS
  Tests site-backup.ps1 and site-restore-check.ps1 against the running site stack, using a temporary folder.
  Exits 1 on any failure.
#>
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$failures = 0
function Test-Step([bool]$ok, [string]$name, [string]$detail = '') {
    if ($ok) { Write-Host "ok    $name" } else { Write-Host "FAIL  $name  $detail"; $script:failures++ }
}
function Invoke-Script([string]$file, [string[]]$scriptArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here $file) @scriptArgs 2>&1 | Out-String
    return @{ Code = $LASTEXITCODE; Out = $out }
}

$dest = Join-Path $env:TEMP "ipmapp-backup-test-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
New-Item -ItemType Directory $dest | Out-Null
try {
    # an old backup that a good run removes and a failed run keeps
    $old = Join-Path $dest 'ipmapp-20200101-0000.dump'
    Set-Content $old 'old' -Encoding ascii
    (Get-Item $old).LastWriteTime = (Get-Date).AddDays(-40)

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest, '-AllowSameDrive', '-DbContainer', 'no_such_container')
    Test-Step ($r.Code -ne 0) 'a failed backup exits non-zero' $r.Out
    Test-Step (Test-Path $old) 'a failed backup deletes no old backup'

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', (Join-Path $dest 'missing\folder'), '-AllowSameDrive')
    Test-Step ($r.Code -ne 0) 'a missing backup folder exits non-zero' $r.Out

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest)
    Test-Step ($r.Code -ne 0 -and $r.Out -match 'same drive') 'a folder on the same drive as Docker''s data is refused' $r.Out

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest, '-AllowSameDrive')
    Test-Step ($r.Code -eq 0) 'a backup succeeds' $r.Out
    $dump = Get-ChildItem $dest -Filter 'ipmapp-*.dump' | Where-Object { $_.Name -ne 'ipmapp-20200101-0000.dump' } | Select-Object -First 1
    $tar = Get-ChildItem $dest -Filter 'ipmapp-*-storage.tar' | Select-Object -First 1
    Test-Step ($null -ne $dump -and $dump.Length -gt 10000) 'it writes the database dump' "$($dump.Length)"
    Test-Step ($null -ne $tar -and $tar.Length -gt 0) 'it writes the stored files'
    Test-Step (-not (Test-Path $old)) 'a good backup removes backups older than 30 days'
    $log = Get-Content (Join-Path $dest 'backup.log') -Raw
    Test-Step ($log -match ' ok ' -and $log -match 'FAILED') 'backup.log records each run' $log

    $r = Invoke-Script 'site-restore-check.ps1' @('-Dump', $dump.FullName)
    Test-Step ($r.Code -eq 0) 'the restore check passes on a good dump' $r.Out

    $bad = Join-Path $dest 'truncated.dump'
    $bytes = [IO.File]::ReadAllBytes($dump.FullName)
    [IO.File]::WriteAllBytes($bad, $bytes[0..([int]($bytes.Length / 2))])
    $r = Invoke-Script 'site-restore-check.ps1' @('-Dump', $bad)
    Test-Step ($r.Code -ne 0) 'the restore check fails on a truncated dump' $r.Out
} finally {
    Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures -eq 0) { Write-Host 'BACKUP CHECKS PASSED'; exit 0 }
Write-Host "$failures BACKUP CHECK(S) FAILED"
exit 1
