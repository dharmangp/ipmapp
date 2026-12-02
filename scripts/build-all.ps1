<#
.SYNOPSIS
  Release builds for web, Android (App Bundle) and Windows (MSIX) against one environment.
.DESCRIPTION
  Reads public values from .env.<Env>: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, SENTRY_DSN,
  GOOGLE_WEB_CLIENT_ID, GOOGLE_IOS_CLIENT_ID. Use -Skip to leave out targets (e.g. android
  until the Android SDK is installed). iOS and macOS are built on a Mac or in Codemagic.
.EXAMPLE
  ./scripts/build-all.ps1 -Env staging
  ./scripts/build-all.ps1 -Env local -Skip android
#>
param(
    [Parameter(Mandatory)][ValidateSet('local', 'site', 'staging', 'production')][string]$Env,
    [ValidateSet('web', 'android', 'windows')][string[]]$Skip = @()
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'env-file.ps1')
$root = Split-Path $PSScriptRoot -Parent
$cfg = Read-EnvFile ".env.$Env"

$defines = @(
    "--dart-define=APP_ENV=$Env",
    "--dart-define=SUPABASE_URL=$(Get-Required $cfg 'SUPABASE_URL' ".env.$Env")",
    "--dart-define=SUPABASE_PUBLISHABLE_KEY=$(Get-Required $cfg 'SUPABASE_PUBLISHABLE_KEY' ".env.$Env")",
    "--dart-define=SENTRY_DSN=$($cfg['SENTRY_DSN'])",
    "--dart-define=GOOGLE_WEB_CLIENT_ID=$($cfg['GOOGLE_WEB_CLIENT_ID'])",
    "--dart-define=GOOGLE_IOS_CLIENT_ID=$($cfg['GOOGLE_IOS_CLIENT_ID'])"
)

function Invoke-Step([string]$label, [scriptblock]$block) {
    Write-Host "==> $label" -ForegroundColor Cyan
    # Flutter writes progress notes to stderr; Windows PowerShell 5.1 would treat them as errors
    # under 'Stop', so judge success by the exit code instead.
    $ErrorActionPreference = 'Continue'
    & $block 2>&1 | ForEach-Object { "$_" } | Out-Host
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) { throw "$label failed (exit $LASTEXITCODE)" }
}

Push-Location (Join-Path $root 'app')
try {
    if ('web' -notin $Skip) {
        Invoke-Step 'web' { flutter build web --release @defines }
    }
    if ('android' -notin $Skip) {
        Invoke-Step 'android app bundle' { flutter build appbundle --release @defines }
    }
    if ('windows' -notin $Skip) {
        Invoke-Step 'windows' { flutter build windows --release @defines }
        # Sign with our own certificate when one is configured; never ship msix's public test certificate.
        $msixArgs = @()
        if ($cfg['MSIX_CERT_PATH']) {
            $msixArgs = @(
                '--certificate-path', $cfg['MSIX_CERT_PATH'],
                '--certificate-password', (Get-Required $cfg 'MSIX_CERT_PASSWORD' ".env.$Env"),
                '--publisher', (Get-Required $cfg 'MSIX_PUBLISHER' ".env.$Env")
            )
        } else {
            Write-Warning "No MSIX_CERT_PATH in .env.${Env}: the installer is signed with msix's public test certificate. Do not install or distribute it."
        }
        Invoke-Step 'msix' { dart run msix:create @msixArgs }
    }
    Write-Host 'Outputs:' -ForegroundColor Green
    if ('web' -notin $Skip) { Write-Host '  app/build/web/' }
    if ('android' -notin $Skip) { Write-Host '  app/build/app/outputs/bundle/release/app-release.aab' }
    if ('windows' -notin $Skip) { Write-Host '  app/build/windows/x64/runner/Release/ipmapp.msix' }
}
finally {
    Pop-Location
}
