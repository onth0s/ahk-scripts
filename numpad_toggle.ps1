# PowerShell helper to toggle the numpad grid.
# Toggles NUMGRID_ENABLED in src\05_config.ahk and reloads AHK via upkey.

$ErrorActionPreference = "Stop"

$configPath = Join-Path $PSScriptRoot "src\05_config.ahk"
if (-not (Test-Path -LiteralPath $configPath)) {
    throw "Config file not found: $configPath"
}

$content = [System.IO.File]::ReadAllText($configPath)
$pattern = '(?m)^(\s*NUMGRID_ENABLED\s*:=\s*)(true|false)\b'
$match = [regex]::Match($content, $pattern)

if (-not $match.Success) {
    throw "NUMGRID_ENABLED setting not found in $configPath"
}

$oldValue = $match.Groups[2].Value
$newValue = if ($oldValue -eq "true") { "false" } else { "true" }

$updated = [regex]::Replace($content, $pattern, "`${1}$newValue", 1)
[System.IO.File]::WriteAllText($configPath, $updated, [System.Text.UTF8Encoding]::new($false))

Write-Host "NUMGRID_ENABLED: $oldValue -> $newValue"

if (-not (Get-Command upkey -ErrorAction SilentlyContinue)) {
    . $PROFILE
}
upkey
