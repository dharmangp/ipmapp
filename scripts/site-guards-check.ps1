<#
.SYNOPSIS
  Tests site.ps1's guards without changing the site: `update` refuses a branch other than main (or a changed
  supabase/ folder), `start` refuses to create a new database when the site's volume is missing, and `status` says a
  set-but-missing backup folder is missing. Exits 1 on any failure.
#>
$ErrorActionPreference = 'Stop'
$failures = 0
function Test-Step([bool]$ok, [string]$name, [string]$detail = '') {
    if ($ok) { Write-Host "ok    $name" } else { Write-Host "FAIL  $name  $detail"; $script:failures++ }
}
function Invoke-Site([string[]]$siteArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'site.ps1') @siteArgs 2>&1 | Out-String
    return @{ Code = $LASTEXITCODE; Out = $out }
}

$branch = (git -C (Split-Path $PSScriptRoot -Parent) rev-parse --abbrev-ref HEAD).Trim()
if ($branch -ne 'main') {
    $r = Invoke-Site @('update')
    Test-Step ($r.Code -ne 0 -and $r.Out -match 'main') "update refuses the '$branch' branch" $r.Out
} else {
    Write-Host 'skip  update-on-a-branch check (on main)'
}

$r = Invoke-Site @('start', '-VolumeName', 'no_such_site_volume')
Test-Step ($r.Code -ne 0 -and $r.Out -match 'no site database') 'start refuses to create a new empty database' $r.Out

$saved = $env:IPMAPP_BACKUP_DIR
try {
    $env:IPMAPP_BACKUP_DIR = 'Z:\no\such\folder'
    $r = Invoke-Site @('status')
    Test-Step ($r.Out -match 'missing' -and $r.Out -notmatch 'not set') 'status says a set but missing backup folder is missing' $r.Out
} finally { $env:IPMAPP_BACKUP_DIR = $saved }

if ($failures -eq 0) { Write-Host 'GUARD CHECKS PASSED'; exit 0 }
Write-Host "$failures GUARD CHECK(S) FAILED"
exit 1
