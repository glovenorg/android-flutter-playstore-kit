<#
.SYNOPSIS
    Creates a release upload keystore and key.properties safely outside git repositories.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AppSlug,

    [string]$CommonName = "Android Release",
    [string]$Organization = "Mobile Studio",
    [string]$Country = "US",
    [string]$KeyAlias = "upload",
    [int]$ValidityDays = 10000,
    [string]$StoreDirectory = (Join-Path $env:USERPROFILE ".android-keystores")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function New-RandomSecret {
    $bytes = New-Object byte[] 24
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($bytes)
    } finally {
        $rng.Dispose()
    }
    $clean = [Convert]::ToBase64String($bytes) -replace '[^a-zA-Z0-9]', ''
    return $clean.Substring(0, [Math]::Min(20, $clean.Length))
}

$keytoolCmd = Get-Command keytool -ErrorAction SilentlyContinue
$keytoolPath = if ($keytoolCmd) { $keytoolCmd.Source } elseif ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME "bin\keytool.exe" } else { "" }
if (-not $keytoolPath -or -not (Test-Path $keytoolPath)) {
    throw "keytool not found. Install JDK 17 and ensure JAVA_HOME is set."
}

$appKeyDir = Join-Path $StoreDirectory $AppSlug
New-Item -ItemType Directory -Path $appKeyDir -Force | Out-Null

$keystorePath = Join-Path $appKeyDir "upload-keystore.jks"
$keyPropsPath = Join-Path $appKeyDir "key.properties"

if (Test-Path $keystorePath) {
    Write-Host "[OK] Keystore already exists at $keystorePath"
    Write-Host "[OK] key.properties path: $keyPropsPath"
    return
}

$storePassword = New-RandomSecret
# PKCS12 keystores require keyPassword to match storePassword
$keyPassword = $storePassword
$dname = "CN=$CommonName, O=$Organization, C=$Country"

& $keytoolPath -genkeypair -v `
    -keystore $keystorePath `
    -storetype PKCS12 `
    -keyalg RSA `
    -keysize 2048 `
    -validity $ValidityDays `
    -alias $KeyAlias `
    -storepass $storePassword `
    -keypass $keyPassword `
    -dname $dname | Out-Host

$escapedKeystore = $keystorePath.Replace("\", "\\")
$propsContent = @"
storePassword=$storePassword
keyPassword=$keyPassword
keyAlias=$KeyAlias
storeFile=$escapedKeystore
"@

Set-Content -Path $keyPropsPath -Value $propsContent -Encoding ASCII

Write-Host ""
Write-Host "Upload keystore created securely OUTSIDE any repository:"
Write-Host "  Keystore:       $keystorePath"
Write-Host "  key.properties: $keyPropsPath"
Write-Host "IMPORTANT: Back up this folder securely (losing an upload key requires Play Console key reset)."
