<#
.SYNOPSIS
  Runs the single-machine "site" Supabase stack, which holds the studio's real data. It sits beside the dev stack with
  its own project id (ipmapp-site), ports (5532x) and Docker volumes, so dev commands never touch it.
.DESCRIPTION
  start   Wait for Docker, start the site, print its API URL and publishable key.
  stop    Stop the site. Its data stays in its Docker volumes.
  update  Regenerate the site config, copy in the repo's migrations and functions, apply only pending migrations
          (never a reset), and set the vault secrets the scheduled jobs use.
  status  The site's state, pending migrations and the newest backup.
  env     Write .env.site (API URL and publishable key) for ./scripts/build-all.ps1 -Env site.
  Never run `supabase db reset --workdir deploy/site`: it would wipe the real data.
.EXAMPLE
  ./scripts/site.ps1 update
#>
param([Parameter(Mandatory)][ValidateSet('start', 'stop', 'update', 'status', 'env')][string]$Cmd)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$site = Join-Path $root 'deploy\site'
$siteSupabase = Join-Path $site 'supabase'
$db = 'supabase_db_ipmapp-site'
$env:PATH += ';C:\Program Files\Docker\Docker\resources\bin'

# The Supabase CLI writes progress to stderr; judge success by exit code (Windows PowerShell 5.1).
function Invoke-Cli([string[]]$cliArgs) {
    $ErrorActionPreference = 'Continue'
    $out = & npx supabase @cliArgs --workdir $site 2>&1 | ForEach-Object { "$_" } | Out-String
    $ErrorActionPreference = 'Stop'
    return @{ Code = $LASTEXITCODE; Out = $out }
}
function Test-SiteRunning {
    $ErrorActionPreference = 'Continue'  # docker writes "no such object" to stderr when the site was never started
    $h = docker inspect -f '{{.State.Health.Status}}' $db 2>$null
    return $h -eq 'healthy'
}
function Get-SiteStatus {
    $r = Invoke-Cli @('status', '-o', 'json')
    if ($r.Code -ne 0) { throw "supabase status failed:`n$($r.Out)" }
    $from = $r.Out.IndexOf('{')
    return ($r.Out.Substring($from, $r.Out.LastIndexOf('}') - $from + 1) | ConvertFrom-Json)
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
function Start-Site {
    Wait-Docker
    if (-not (Test-Path (Join-Path $siteSupabase 'config.jsonc'))) { throw 'The site is not set up yet. Run ./scripts/site.ps1 update first.' }
    $r = Invoke-Cli @('start')
    if ($r.Code -ne 0) { throw "supabase start failed:`n$($r.Out)" }
    $s = Get-SiteStatus
    Write-Host "Site running. API: $($s.API_URL)"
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

switch ($Cmd) {
    'start' { Start-Site }
    'stop' {
        $r = Invoke-Cli @('stop')
        if ($r.Code -ne 0) { throw "supabase stop failed:`n$($r.Out)" }
        Write-Host 'Site stopped. Its data is kept.'
    }
    'update' {
        Sync-Repo
        if (Test-SiteRunning) {
            $r = Invoke-Cli @('migration', 'up', '--local')
            if ($r.Code -ne 0) { throw "migration up failed:`n$($r.Out)" }
            Write-Host 'Pending migrations applied.'
        } else {
            Start-Site  # a first start applies every migration
        }
        Set-VaultSecrets
        Write-Host 'Site updated.'
    }
    'status' {
        if (Test-SiteRunning) { Write-Host 'Site: running' } else { Write-Host 'Site: stopped' }
        $r = Invoke-Cli @('migration', 'list', '--local')
        Write-Host $r.Out
        $dir = $env:IPMAPP_BACKUP_DIR
        if ($dir -and (Test-Path $dir)) {
            $last = Get-ChildItem $dir -Filter 'ipmapp-*.dump' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($last) { Write-Host "Newest backup: $($last.Name), $([int]((Get-Date) - $last.LastWriteTime).TotalHours) hours old" }
            else { Write-Host "No backups yet in $dir" }
        } else { Write-Host 'Backup folder not set (IPMAPP_BACKUP_DIR).' }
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
