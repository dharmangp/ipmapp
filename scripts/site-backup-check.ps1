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
function Get-Backups { @(Get-ChildItem $dest -Filter 'ipmapp-*' | Where-Object { $_.Name -notlike 'ipmapp-2020*' }) }

$dest = Join-Path $env:TEMP "ipmapp-backup-test-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
New-Item -ItemType Directory $dest | Out-Null
try {
    # eight old backups (40-47 days old): a good run keeps the newest 7 backups in all, a failed run keeps everything
    $fakes = foreach ($i in 0..7) {
        $stamp = "202001$('{0:d2}' -f (10 + $i))-0000"
        foreach ($f in "ipmapp-$stamp.dump", "ipmapp-$stamp-storage.tar") {
            $p = Join-Path $dest $f
            Set-Content $p 'old' -Encoding ascii
            (Get-Item $p).LastWriteTime = (Get-Date).AddDays(-47 + $i)
        }
        $stamp
    }

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest, '-AllowSameDrive', '-DbContainer', 'no_such_container')
    Test-Step ($r.Code -ne 0) 'a failed backup exits non-zero' $r.Out
    Test-Step ((Get-ChildItem $dest -Filter 'ipmapp-2020*').Count -eq 16) 'a failed backup deletes no old backup'
    Test-Step ((Get-Backups).Count -eq 0) 'a failed backup leaves no backup-named file' ((Get-Backups).Name -join ', ')

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest, '-AllowSameDrive', '-StorageContainer', 'no_such_container')
    Test-Step ($r.Code -ne 0 -and (Get-Backups).Count -eq 0) 'a backup whose files step fails leaves no dump behind' ((Get-Backups).Name -join ', ')

    $missing = Join-Path $dest 'missing\folder'
    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $missing, '-AllowSameDrive')
    Test-Step ($r.Code -ne 0) 'a missing backup folder exits non-zero' $r.Out
    $always = Get-Content (Join-Path $env:LOCALAPPDATA 'IPMAPP\backup.log') -Tail 1
    Test-Step ($always -match 'FAILED' -and $always -match [regex]::Escape($missing)) 'a missing folder is written to the local backup log' "$always"

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest)
    Test-Step ($r.Code -ne 0 -and $r.Out -match 'same drive') 'a folder on the same drive as Docker''s data is refused' $r.Out

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest, '-AllowSameDrive', '-MinFreeMB', '99999999')
    Test-Step ($r.Code -ne 0 -and $r.Out -match 'free space' -and (Get-Backups).Count -eq 0) 'too little free space is refused before writing' $r.Out

    $r = Invoke-Script 'site-backup.ps1' @('-Dest', $dest, '-AllowSameDrive')
    Test-Step ($r.Code -eq 0) 'a backup succeeds' $r.Out
    $dump = Get-ChildItem $dest -Filter 'ipmapp-*.dump' | Where-Object { $_.Name -notlike 'ipmapp-2020*' } | Select-Object -First 1
    $tar = Get-ChildItem $dest -Filter 'ipmapp-*-storage.tar' | Where-Object { $_.Name -notlike 'ipmapp-2020*' } | Select-Object -First 1
    Test-Step ($null -ne $dump -and $dump.Length -gt 10000) 'it writes the database dump' "$($dump.Length)"
    Test-Step ($null -ne $tar -and $tar.Length -gt 0) 'it writes the stored files'
    $left = @(Get-ChildItem $dest -Filter 'ipmapp-2020*.dump' | ForEach-Object { $_.Name.Substring(7, 13) } | Sort-Object)
    Test-Step ($left.Count -eq 6 -and $left[0] -eq $fakes[2]) 'rotation keeps the newest 7 backups and removes only older ones' ($left -join ', ')
    Test-Step (-not (Test-Path (Join-Path $dest "ipmapp-$($fakes[0])-storage.tar"))) 'a removed backup takes its files archive with it'
    $log = Get-Content (Join-Path $dest 'backup.log') -Raw
    Test-Step ($log -match ' ok ' -and $log -match 'firms=\d+') 'backup.log records each run with its row counts' $log

    $r = Invoke-Script 'site-restore-check.ps1' @('-Dump', $dump.FullName, '-StorageTar', $tar.FullName)
    Test-Step ($r.Code -eq 0) 'the restore check passes on a good backup' $r.Out

    $bytes = [IO.File]::ReadAllBytes($dump.FullName)
    foreach ($cut in 0.5, 0.95) {
        $bad = Join-Path $dest "cut-$cut.dump"
        [IO.File]::WriteAllBytes($bad, $bytes[0..([int]($bytes.Length * $cut))])
        $r = Invoke-Script 'site-restore-check.ps1' @('-Dump', $bad)
        Test-Step ($r.Code -ne 0) "the restore check fails on a dump cut at $([int]($cut * 100))%" $r.Out
    }
} finally {
    Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures -eq 0) { Write-Host 'BACKUP CHECKS PASSED'; exit 0 }
Write-Host "$failures BACKUP CHECK(S) FAILED"
exit 1
