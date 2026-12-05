<#
.SYNOPSIS
    Bootstraps a Windows 10/11 PC for Flutter + Android Play Store (.aab) development without requiring Administrator rights.
.DESCRIPTION
    Installs portable Eclipse Temurin JDK 17, GitHub CLI, PortableGit, Python 3.12 + Pillow,
    Android SDK Command-line Tools (platform-tools, build-tools;35.0.0, platforms;android-35),
    and the latest stable Flutter SDK on the selected drive (default D:\).
#>
[CmdletBinding()]
param(
    [string]$FlutterRoot = "D:\dev\flutter",
    [string]$AndroidSdkRoot = "D:\Android\Sdk",
    [string]$GradleUserHome = "D:\Android\gradle-home",
    [string]$PubCache = "D:\dev\pub-cache",
    [string]$ToolsRoot = "D:\dev\tools",
    [string]$AndroidApiLevel = "36",
    [string]$BuildToolsVersion = "36.0.0",
    [string]$NdkVersion = "28.2.13676358"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Refresh-SessionPath {
    $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = ($userPath, $machinePath -join ";")
}

function Add-UserPathEntry {
    param([string]$Entry, [switch]$Prepend)
    $current = [Environment]::GetEnvironmentVariable("Path", "User")
    $parts = @()
    if ($current) {
        $parts = $current -split ";" | Where-Object { $_ -and $_.Trim() -ne "" -and $_ -ne $Entry }
    }
    $newParts = if ($Prepend) { @($Entry) + $parts } else { $parts + @($Entry) }
    [Environment]::SetEnvironmentVariable("Path", ($newParts -join ";"), "User")
}

function Expand-ZipFast {
    param([string]$ZipPath, [string]$DestDir)
    New-Item -ItemType Directory -Path $DestDir -Force | Out-Null
    $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
    if ($tar) {
        & $tar.Source -xf $ZipPath -C $DestDir
        if ($LASTEXITCODE -eq 0) { return }
    }
    Expand-Archive -Path $ZipPath -DestinationPath $DestDir -Force
}

function Download-File {
    param([string]$Url, [string]$OutFile)
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -fSL --retry 3 -o $OutFile $Url
        if ($LASTEXITCODE -ne 0) { throw "curl download failed for $Url" }
    } else {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing
    }
}

Write-Host "=== 1. Creating directories ==="
$flutterParent = Split-Path -Parent $FlutterRoot
New-Item -ItemType Directory -Path $flutterParent, $AndroidSdkRoot, $GradleUserHome, $PubCache, $ToolsRoot -Force | Out-Null

Write-Host "=== 2. Installing Temurin JDK 17 (portable, no UAC) ==="
$jdkDir = Join-Path $ToolsRoot "jdk-17"
if (-not (Test-Path (Join-Path $jdkDir "bin\java.exe"))) {
    $jdkZip = Join-Path $env:TEMP "temurin17.zip"
    Download-File -Url "https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse" -OutFile $jdkZip
    $jdkTmp = Join-Path $env:TEMP "jdk17-tmp"
    if (Test-Path $jdkTmp) { Remove-Item $jdkTmp -Recurse -Force }
    Expand-Archive -Path $jdkZip -DestinationPath $jdkTmp -Force
    $inner = Get-ChildItem $jdkTmp -Directory | Select-Object -First 1
    if (Test-Path $jdkDir) { Remove-Item $jdkDir -Recurse -Force }
    Move-Item $inner.FullName $jdkDir
    Remove-Item $jdkZip, $jdkTmp -Recurse -Force -ErrorAction SilentlyContinue
}
[Environment]::SetEnvironmentVariable("JAVA_HOME", $jdkDir, "User")
$env:JAVA_HOME = $jdkDir
Add-UserPathEntry -Entry (Join-Path $jdkDir "bin")

Write-Host "=== 3. Installing GitHub CLI & PortableGit (no UAC) ==="
$ghDir = Join-Path $ToolsRoot "gh"
if (-not (Test-Path (Join-Path $ghDir "bin\gh.exe"))) {
    $ghRel = Invoke-RestMethod -Uri "https://api.github.com/repos/cli/cli/releases/latest" -Headers @{"User-Agent"="antigravity-setup"}
    $ghAsset = $ghRel.assets | Where-Object { $_.name -match '^gh_.*_windows_amd64\.zip$' } | Select-Object -First 1
    $ghZip = Join-Path $env:TEMP "gh.zip"
    Download-File -Url $ghAsset.browser_download_url -OutFile $ghZip
    if (Test-Path $ghDir) { Remove-Item $ghDir -Recurse -Force }
    Expand-Archive -Path $ghZip -DestinationPath $ghDir -Force
    Remove-Item $ghZip -Force -ErrorAction SilentlyContinue
}
Add-UserPathEntry -Entry (Join-Path $ghDir "bin")

$gitDir = Join-Path $ToolsRoot "git"
if (-not (Test-Path (Join-Path $gitDir "cmd\git.exe"))) {
    $gitRel = Invoke-RestMethod -Uri "https://api.github.com/repos/git-for-windows/git/releases/latest" -Headers @{"User-Agent"="antigravity-setup"}
    $gitAsset = $gitRel.assets | Where-Object { $_.name -match '^PortableGit-.*-64-bit\.7z\.exe$' } | Select-Object -First 1
    $gitExe = Join-Path $env:TEMP "PortableGit.exe"
    Download-File -Url $gitAsset.browser_download_url -OutFile $gitExe
    $proc = Start-Process -FilePath $gitExe -ArgumentList "-o`"$gitDir`"", "-y" -Wait -PassThru
    if ($proc.ExitCode -ne 0) { throw "PortableGit extract failed with $($proc.ExitCode)" }
    Remove-Item $gitExe -Force -ErrorAction SilentlyContinue
}
Add-UserPathEntry -Entry (Join-Path $gitDir "cmd")

Write-Host "=== 4. Installing Python 3.12 (user scope) + Pillow ==="
$pyExe = Get-ChildItem "$env:LOCALAPPDATA\Programs\Python" -Recurse -Filter "python.exe" -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch "WindowsApps" } |
    Select-Object -First 1
if (-not $pyExe) {
    winget install --id Python.Python.3.12 -e --source winget --scope user --accept-package-agreements --accept-source-agreements --silent
    $pyExe = Get-ChildItem "$env:LOCALAPPDATA\Programs\Python" -Recurse -Filter "python.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch "WindowsApps" } |
        Select-Object -First 1
}
if ($pyExe) {
    $pyDir = Split-Path -Parent $pyExe.FullName
    Add-UserPathEntry -Entry (Join-Path $pyDir "Scripts") -Prepend
    Add-UserPathEntry -Entry $pyDir -Prepend
    & $pyExe.FullName -m pip install --upgrade pip pillow | Out-Host
}

Write-Host "=== 5. Installing Android SDK Command-line Tools ==="
$cmdlineLatestDir = Join-Path $AndroidSdkRoot "cmdline-tools\latest"
$sdkManagerBat = Join-Path $cmdlineLatestDir "bin\sdkmanager.bat"

if (-not (Test-Path $sdkManagerBat)) {
    $repoXml = (Invoke-WebRequest -Uri "https://dl.google.com/android/repository/repository2-3.xml" -UseBasicParsing).Content
    $matches = [regex]::Matches($repoXml, 'commandlinetools-win-(\d+)_latest\.zip')
    if ($matches.Count -eq 0) {
        throw "Could not find Android command-line tools ZIP in repository2-3.xml."
    }
    $latestMatch = $matches | Sort-Object { [long]$_.Groups[1].Value } -Descending | Select-Object -First 1
    $cmdlineUrl = "https://dl.google.com/android/repository/$($latestMatch.Value)"
    $zipPath = Join-Path $env:TEMP "android-cmdlinetools.zip"
    $extractTemp = Join-Path $env:TEMP "android-cmdlinetools-extract"
    if (Test-Path $extractTemp) { Remove-Item $extractTemp -Recurse -Force }

    Write-Host "Downloading $cmdlineUrl ..."
    Download-File -Url $cmdlineUrl -OutFile $zipPath
    Expand-Archive -Path $zipPath -DestinationPath $extractTemp -Force

    New-Item -ItemType Directory -Path (Join-Path $AndroidSdkRoot "cmdline-tools") -Force | Out-Null
    $extractedInner = Join-Path $extractTemp "cmdline-tools"
    if (Test-Path $cmdlineLatestDir) { Remove-Item $cmdlineLatestDir -Recurse -Force }
    Move-Item -Path $extractedInner -Destination $cmdlineLatestDir
    Remove-Item $zipPath, $extractTemp -Recurse -Force -ErrorAction SilentlyContinue
}

[Environment]::SetEnvironmentVariable("ANDROID_HOME", $AndroidSdkRoot, "User")
[Environment]::SetEnvironmentVariable("ANDROID_SDK_ROOT", $AndroidSdkRoot, "User")
[Environment]::SetEnvironmentVariable("GRADLE_USER_HOME", $GradleUserHome, "User")
[Environment]::SetEnvironmentVariable("PUB_CACHE", $PubCache, "User")
$env:ANDROID_HOME = $AndroidSdkRoot
$env:ANDROID_SDK_ROOT = $AndroidSdkRoot
$env:GRADLE_USER_HOME = $GradleUserHome
$env:PUB_CACHE = $PubCache

$globalGradleProps = Join-Path $GradleUserHome "gradle.properties"
if (-not (Test-Path $globalGradleProps)) {
    Set-Content -Path $globalGradleProps -Value @"
org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=768m -XX:+HeapDumpOnOutOfMemoryError
kotlin.daemon.jvmargs=-Xmx768m
kotlin.incremental=false
"@ -Encoding ASCII
}

Add-UserPathEntry -Entry (Join-Path $AndroidSdkRoot "platform-tools")
Add-UserPathEntry -Entry (Join-Path $cmdlineLatestDir "bin")
Add-UserPathEntry -Entry (Join-Path $FlutterRoot "bin")
Refresh-SessionPath

Write-Host "=== 6. Installing Android SDK packages & accepting licenses ==="
$yesStream = 1..50 | ForEach-Object { "y" }
$yesStream | & $sdkManagerBat --sdk_root="$AndroidSdkRoot" --licenses | Out-Host
$pkgFile = Join-Path $env:TEMP "android-sdk-packages.txt"
@(
    "platform-tools"
    "platforms;android-$AndroidApiLevel"
    "build-tools;$BuildToolsVersion"
    "ndk;$NdkVersion"
) | Set-Content -Path $pkgFile -Encoding ASCII
& $sdkManagerBat --sdk_root="$AndroidSdkRoot" --package_file="$pkgFile" | Out-Host
Remove-Item $pkgFile -Force -ErrorAction SilentlyContinue

Write-Host "=== 7. Installing Flutter SDK (latest stable) ==="
$flutterBat = Join-Path $FlutterRoot "bin\flutter.bat"
if (-not (Test-Path $flutterBat)) {
    $releasesJson = Invoke-RestMethod -Uri "https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json"
    $stableHash = $releasesJson.current_release.stable
    $stableRelease = $releasesJson.releases | Where-Object { $_.hash -eq $stableHash } | Select-Object -First 1
    if (-not $stableRelease) {
        throw "Could not resolve latest stable Flutter Windows release."
    }
    $flutterUrl = "$($releasesJson.base_url)/$($stableRelease.archive)"
    $flutterZip = Join-Path $env:TEMP "flutter_windows_stable.zip"
    Write-Host "Downloading Flutter $($stableRelease.version) from $flutterUrl ..."
    Download-File -Url $flutterUrl -OutFile $flutterZip

    $actualHash = (Get-FileHash -Path $flutterZip -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne $stableRelease.sha256.ToLowerInvariant()) {
        throw "Flutter ZIP SHA-256 mismatch! Expected $($stableRelease.sha256), got $actualHash"
    }

    Expand-ZipFast -ZipPath $flutterZip -DestDir $flutterParent
    Remove-Item $flutterZip -Force -ErrorAction SilentlyContinue
}

& $flutterBat config --android-sdk "$AndroidSdkRoot" | Out-Host
$yesStream | & $flutterBat doctor --android-licenses | Out-Host
& $flutterBat doctor -v | Out-Host

Write-Host "=== Setup complete! Open a new terminal to ensure all PATH updates take effect. ==="
