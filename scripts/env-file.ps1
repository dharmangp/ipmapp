# Shared helper: reads KEY=VALUE lines from a .env file at the repo root into a hashtable.
function Read-EnvFile {
    param([Parameter(Mandatory)][string]$Name)
    $root = Split-Path $PSScriptRoot -Parent
    $path = Join-Path $root $Name
    if (-not (Test-Path $path)) {
        throw "Missing $Name at the repo root. Copy .env.example to $Name and fill it in."
    }
    $values = @{}
    foreach ($line in Get-Content $path) {
        $t = $line.Trim()
        if ($t -eq '' -or $t.StartsWith('#')) { continue }
        $i = $t.IndexOf('=')
        if ($i -lt 1) { continue }
        $values[$t.Substring(0, $i).Trim()] = $t.Substring($i + 1).Trim()
    }
    return $values
}

function Get-Required {
    param([hashtable]$Values, [string]$Key, [string]$File)
    $v = $Values[$Key]
    if ([string]::IsNullOrWhiteSpace($v)) { throw "$Key is empty in $File." }
    return $v
}
