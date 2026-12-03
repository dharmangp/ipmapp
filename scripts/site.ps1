<#
.SYNOPSIS
  Runs the single-machine "site" Supabase stack, which holds the studio's real data. It sits beside the dev stack with
  its own project id (ipmapp-site), ports (5532x) and Docker volumes, so dev commands never touch it.
.DESCRIPTION
  start   Wait for Docker, start the site, print its API URL and warn when the newest backup is old. Refuses to create
          a new empty database when the site's database volume is missing (run `update` to create the site).
  stop    Stop the site. Its data stays in its Docker volumes.
  update  Regenerate the site config, copy in the migrations and functions from a clean `main`, start the site if
          needed, apply only pending migrations (never a reset), and set the vault secrets the scheduled jobs use.
          -AllowBranch lets it run from another branch or a changed supabase/ folder (testing, or a restore that needs
          an older version).
  status  The site's state, pending migrations and the newest backup.
  env     Write .env.site (API URL and publishable key) for ./scripts/build-all.ps1 -Env site.
  Never run `supabase db reset --workdir deploy/site`: it would wipe the real data.
.EXAMPLE
  ./scripts/site.ps1 update
#>
param(
    [Parameter(Mandatory)][ValidateSet('start', 'stop', 'update', 'status', 'env')][string]$Cmd,
    [switch]$AllowBranch,
    [string]$VolumeName = 'supabase_db_ipmapp-site'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$site = Join-Path $root 'deploy\site'
$siteSupabase = Join-Path $site 'supabase'
$db = 'supabase_db_ipmapp-site'
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'

# The Supabase CLI writes progress to stderr; judge success by exit code (Windows PowerShell 5.1).
function Invoke-Cli([string[]]$cliArgs) {
    $ErrorActionPreference = 'Continue'
    # Run from the repo: elsewhere (a scheduled task starts in System32) npx can't see the project's Supabase CLI and
    # waits forever on a hidden "install this package?" prompt.
    Push-Location $root
    try { $out = & npx supabase @cliArgs --workdir $site 2>&1 | ForEach-Object { "$_" } | Out-String; $code = $LASTEXITCODE }
    finally { Pop-Location }
    $ErrorActionPreference = 'Stop'
    return @{ Code = $code; Out = $out }
}
function Get-Health {
    $ErrorActionPreference = 'Continue'  # docker writes "no such object" to stderr when the site was never started
    return (docker inspect -f '{{.State.Health.Status}}' $db 2>$null)
}
function Get-Json([string]$text) {
    $from = $text.IndexOf('{')
    return ($text.Substring($from, $text.LastIndexOf('}') - $from + 1) | ConvertFrom-Json)
}
function Get-SiteStatus {
    $r = Invoke-Cli @('status', '-o', 'json')
    if ($r.Code -ne 0) { throw "supabase status failed:`n$($r.Out)" }
    return Get-Json $r.Out
}
function Wait-Docker {
    $ErrorActionPreference = 'Continue'
    for ($i = 0; $i -lt 36; $i++) {
        docker info *> $null
        if ($LASTEXITCODE -eq 0) { return }
        Start-Sleep -Seconds 5
    }
    throw 'Docker is not running. Start Docker Desktop (Settings > General > Start Docker Desktop when you sign in).'
}
function Wait-Healthy {
    for ($i = 0; $i -lt 36; $i++) {
        if ((Get-Health) -eq 'healthy') { return }
        Start-Sleep -Seconds 5
    }
    throw "The site database did not become ready ($(Get-Health))."
}
function Test-VolumeExists {
    $ErrorActionPreference = 'Continue'
    docker volume inspect $VolumeName *> $null
    return $LASTEXITCODE -eq 0
}
function Start-Site([switch]$Create) {
    Wait-Docker
    if (-not (Test-Path (Join-Path $siteSupabase 'config.jsonc'))) { throw 'The site is not set up yet. Run ./scripts/site.ps1 update first.' }
    # Without its volume, `supabase start` would quietly make a brand-new empty database, and the nightly backups would
    # then copy an empty site. Only `update` (first-time setup, or before a restore) may create it.
    if (-not $Create -and -not (Test-VolumeExists)) {
        throw "There is no site database (Docker volume $VolumeName is missing). If this is a new PC or the data was lost, run ./scripts/site.ps1 update, then restore the newest backup (docs/operations.md). Nothing was created."
    }
    $r = Invoke-Cli @('start')
    if ($r.Code -ne 0) { throw "supabase start failed:`n$($r.Out)" }
    Wait-Healthy
    Write-Host "Site running. API: $((Get-SiteStatus).API_URL)"
}
function Assert-CleanMain {
    if ($AllowBranch) { return }
    $ErrorActionPreference = 'Continue'
    $branch = (git -C $root rev-parse --abbrev-ref HEAD 2>$null | Out-String).Trim()
    $changes = (git -C $root status --porcelain -- supabase 2>$null | Out-String).Trim()
    $ErrorActionPreference = 'Stop'
    if ($branch -ne 'main') { throw "update copies migrations into the real data, so it runs from main only (this is '$branch'). Switch to main, or pass -AllowBranch if you mean it." }
    if ($changes) { throw "supabase/ has uncommitted changes; commit them on main first (or pass -AllowBranch):`n$changes" }
}
function Set-VaultSecrets {
    $s = Get-SiteStatus
    $url = 'http://supabase_kong_ipmapp-site:8000/functions/v1'  # the API gateway, as the db container sees it
    $sql = @"
do `$`$
declare
  r record;
begin
  for r in select * from (values ('functions_url', '$url'), ('service_role_key', '$($s.SERVICE_ROLE_KEY)')) v(name, secret) loop
    if exists (select 1 from vault.secrets where name = r.name) then
      perform vault.update_secret((select id from vault.secrets where name = r.name), r.secret);
    else
      perform vault.create_secret(r.secret, r.name);
    end if;
  end loop;
end
`$`$;
"@
    $sql | docker exec -i $db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'setting the vault secrets failed' }
}
function Sync-Repo {
    Push-Location $root
    try { node scripts/site-config.mjs | Out-Null } finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw 'site-config.mjs failed' }
    foreach ($d in 'migrations', 'functions') {
        # /MIR keeps the site an exact copy; .env* files (the site's own secrets) are left alone.
        robocopy (Join-Path $root "supabase\$d") (Join-Path $siteSupabase $d) /MIR /XF '.env*' /NJH /NJS /NFL /NDL /NP | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "copying $d failed (robocopy $LASTEXITCODE)" }
    }
    $global:LASTEXITCODE = 0
}
function Show-Backups {
    $dir = $env:IPMAPP_BACKUP_DIR
    if (-not $dir) { Write-Host 'Backups: no backup folder set (run ./scripts/site-install-tasks.ps1).'; return }
    if (-not (Test-Path $dir)) { Write-Host "Backups: the backup folder $dir is missing (is the drive plugged in?). No backups are being made."; return }
    $last = Get-ChildItem $dir -File | Where-Object { $_.Name -match '^ipmapp-\d{8}-\d{4}\.dump$' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $last) { Write-Host "Backups: none yet in $dir."; return }
    $days = ((Get-Date) - $last.LastWriteTime).TotalDays
    if ($days -gt 2) { Write-Host "Backups: WARNING the newest backup ($($last.Name)) is $([int]$days) days old. Check $dir\backup.log." }
    else { Write-Host "Backups: newest is $($last.Name), $([int]($days * 24)) hours old." }
}

switch ($Cmd) {
    'start' {
        Start-Site
        Show-Backups
    }
    'stop' {
        $r = Invoke-Cli @('stop')
        if ($r.Code -ne 0) { throw "supabase stop failed:`n$($r.Out)" }
        Write-Host 'Site stopped. Its data is kept.'
    }
    'update' {
        Assert-CleanMain
        Sync-Repo
        if ((Get-Health) -ne 'healthy') { Start-Site -Create }
        # Always apply pending migrations: starting a site that already has its volume does not apply them.
        $r = Invoke-Cli @('migration', 'up')
        if ($r.Code -ne 0) { throw "migration up failed:`n$($r.Out)" }
        Set-VaultSecrets
        Write-Host 'Site updated.'
    }
    'status' {
        if ((Get-Health) -eq 'healthy') { Write-Host 'Site: running' } else { Write-Host 'Site: stopped' }
        $r = Invoke-Cli @('migration', 'list')
        if ($r.Code -eq 0 -and $r.Out.Contains('"migrations"')) {
            $pending = @((Get-Json $r.Out).migrations | Where-Object { -not $_.remote }).Count
            Write-Host "Pending migrations: $pending"
        } else { Write-Host 'Pending migrations: unknown (is the site running?)' }
        Show-Backups
    }
    'env' {
        $s = Get-SiteStatus
        $local = Join-Path $root '.env.local'
        $keep = if (Test-Path $local) { Get-Content $local | Where-Object { $_ -match '^(MSIX_|SENTRY_|GOOGLE_)' } } else { @() }
        $lines = @('# Generated by ./scripts/site.ps1 env: the single-machine site stack.', "SUPABASE_URL=$($s.API_URL)",
                   "SUPABASE_PUBLISHABLE_KEY=$($s.PUBLISHABLE_KEY)") + $keep
        Set-Content -Path (Join-Path $root '.env.site') -Value $lines -Encoding utf8
        Write-Host 'Wrote .env.site'
    }
}
