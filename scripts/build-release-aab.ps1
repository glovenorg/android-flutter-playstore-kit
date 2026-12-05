<#
.SYNOPSIS
    Analyzes, tests, builds, and verifies a signed release Android App Bundle (.aab) for Google Play Store.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectDir,

    [switch]$SkipTests,
    [switch]$Obfuscate
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
if (-not $flutterCmd) {
    throw "flutter not found in PATH."
}

$resolvedProject = (Resolve-Path $ProjectDir).Path
$keyProps = Join-Path $resolvedProject "android\key.properties"
if (-not (Test-Path $keyProps)) {
    throw "Missing $keyProps. Run scripts/new-keystore.ps1 and place key.properties in android/ before building release AAB."
}

Push-Location $resolvedProject
try {
    Write-Host "=== 1. flutter pub get ==="
    & $flutterCmd.Source pub get | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed." }

    Write-Host "=== 2. flutter analyze ==="
    & $flutterCmd.Source analyze | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter analyze failed." }

    if (-not $SkipTests) {
        Write-Host "=== 3. flutter test ==="
        & $flutterCmd.Source test | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "flutter test failed." }
    }

    Write-Host "=== 4. Building signed release AAB ==="
    $buildArgs = @("build", "appbundle", "--release")
    if ($Obfuscate) {
        $symbolsDir = Join-Path $resolvedProject "build\app\outputs\symbols"
        New-Item -ItemType Directory -Path $symbolsDir -Force | Out-Null
        $buildArgs += @("--obfuscate", "--split-debug-info=$symbolsDir")
    }
    & $flutterCmd.Source @buildArgs | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "flutter build appbundle failed." }

    $aabPath = Join-Path $resolvedProject "build\app\outputs\bundle\release\app-release.aab"
    if (-not (Test-Path $aabPath)) {
        throw "Expected AAB not found at $aabPath"
    }

    $jarsignerCmd = Get-Command jarsigner -ErrorAction SilentlyContinue
    $jarsignerPath = if ($jarsignerCmd) { $jarsignerCmd.Source } elseif ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME "bin\jarsigner.exe" } else { "" }
    if ($jarsignerPath -and (Test-Path $jarsignerPath)) {
        Write-Host "=== 5. Verifying AAB signature ==="
        $sigOutput = & $jarsignerPath -verify -verbose -certs $aabPath 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0 -or $sigOutput -notmatch "jar verified") {
            throw "AAB signature verification failed!`n$sigOutput"
        }
        if ($sigOutput -match "CN=Android Debug") {
            throw "AAB is signed with Android Debug key! Google Play will reject debug-signed bundles."
        }
        Write-Host "[OK] Release AAB signature verified (non-debug)."
    }

    $aabInfo = Get-Item $aabPath
    $sizeMB = [math]::Round($aabInfo.Length / 1MB, 2)
    $sha256 = (Get-FileHash -Path $aabPath -Algorithm SHA256).Hash

    Write-Host ""
    Write-Host "=== Release AAB Ready for Google Play ==="
    Write-Host "  Path:   $aabPath"
    Write-Host "  Size:   $sizeMB MB (Play Store base limit: 200 MB)"
    Write-Host "  SHA256: $sha256"
}
finally {
    Pop-Location
}
