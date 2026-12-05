<#
.SYNOPSIS
    Generates Google Play Store graphics (512x512 icon, 1024x500 feature graphic, phone & tablet screenshots).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AppName,

    [Parameter(Mandatory = $true)]
    [string]$OutDir,

    [string]$Tagline = "Fast, private, and built for Android",
    [string]$PrimaryColor = "#1D4ED8",
    [string]$AccentColor = "#0F172A",
    [string]$LogoPath = "",
    [string]$Capture1Path = "",
    [string]$Capture2Path = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$pyCmd = Get-Command python -ErrorAction SilentlyContinue
$pythonPath = if ($pyCmd -and $pyCmd.Source -notmatch "WindowsApps") { $pyCmd.Source } else {
    $found = Get-ChildItem "$env:LOCALAPPDATA\Programs\Python" -Recurse -Filter "python.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch "WindowsApps" } |
        Select-Object -First 1
    if ($found) { $found.FullName } else { "" }
}

if (-not $pythonPath) {
    throw "Python 3 not found. Run scripts/setup-windows-pc.ps1 first."
}

$pyScript = Join-Path $PSScriptRoot "generate_play_assets.py"
$argsList = @(
    $pyScript,
    "--app-name", $AppName,
    "--tagline", $Tagline,
    "--out-dir", $OutDir,
    "--primary-color", $PrimaryColor,
    "--accent-color", $AccentColor
)
if ($LogoPath) { $argsList += @("--logo", $LogoPath) }
if ($Capture1Path) { $argsList += @("--capture-1", $Capture1Path) }
if ($Capture2Path) { $argsList += @("--capture-2", $Capture2Path) }

& $pythonPath @argsList
if ($LASTEXITCODE -ne 0) {
    throw "Asset generation failed with exit code $LASTEXITCODE"
}
