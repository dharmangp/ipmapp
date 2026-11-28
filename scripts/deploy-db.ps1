<#
.SYNOPSIS
  Applies supabase/migrations to the staging or production Supabase project.
.DESCRIPTION
  Reads SUPABASE_PROJECT_REF and SUPABASE_DB_PASSWORD from .env.<Env>.
  Production is refused unless every local migration is already applied on staging,
  and you must type PRODUCTION to confirm.
.EXAMPLE
  ./scripts/deploy-db.ps1 -Env staging
#>
param(
    [Parameter(Mandatory)][ValidateSet('staging', 'production')][string]$Env
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'env-file.ps1')
$root = Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    # The Supabase CLI writes progress to stderr; judge success by exit code (Windows PowerShell 5.1).
    function Invoke-Cli([string[]]$cliArgs) {
        $ErrorActionPreference = 'Continue'
        $out = & npx supabase @cliArgs 2>&1 | ForEach-Object { "$_" } | Out-String
        $ErrorActionPreference = 'Stop'
        return @{ Code = $LASTEXITCODE; Out = $out }
    }

    function Connect-Project([string]$name) {
        $cfg = Read-EnvFile ".env.$name"
        $ref = Get-Required $cfg 'SUPABASE_PROJECT_REF' ".env.$name"
        $env:SUPABASE_DB_PASSWORD = Get-Required $cfg 'SUPABASE_DB_PASSWORD' ".env.$name"
        $r = Invoke-Cli @('link', '--project-ref', $ref)
        if ($r.Code -ne 0) { throw "supabase link failed for ${name}:`n$($r.Out)" }
    }

    # Local migration versions that are not applied on the linked project.
    function Get-MissingRemote {
        $r = Invoke-Cli @('migration', 'list', '--linked')
        if ($r.Code -ne 0) { throw "supabase migration list failed:`n$($r.Out)" }
        $missing = @()
        foreach ($line in $r.Out -split "`n") {
            if ($line -match '^\s*(\d{14})\s*\|\s*(\d{14})?\s*\|') {
                if (-not $Matches[2]) { $missing += $Matches[1] }
            }
        }
        return $missing
    }

    if ($Env -eq 'production') {
        Write-Host 'Checking staging is up to date first...'
        Connect-Project 'staging'
        $missing = Get-MissingRemote
        if ($missing.Count -gt 0) {
            throw "Staging is missing migrations: $($missing -join ', '). Deploy and test on staging first."
        }
        $answer = Read-Host 'This changes the PRODUCTION database. Type PRODUCTION to continue'
        if ($answer -cne 'PRODUCTION') { throw 'Cancelled.' }
    }

    Connect-Project $Env
    $push = Invoke-Cli @('db', 'push')
    Write-Host $push.Out
    if ($push.Code -ne 0) { throw 'supabase db push failed' }

    $left = Get-MissingRemote
    if ($left.Count -gt 0) { throw "Still not applied: $($left -join ', ')" }
    Write-Host "All migrations applied on $Env." -ForegroundColor Green
}
finally {
    Remove-Item Env:SUPABASE_DB_PASSWORD -ErrorAction SilentlyContinue
    Pop-Location
}
