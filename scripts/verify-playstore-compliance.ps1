<#
.SYNOPSIS
    Runs a pre-flight Google Play Store technical & policy compliance audit on a Flutter project, AAB, assets, and Privacy Policy.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectDir,

    [string]$AabPath = "",
    [string]$AssetsDir = "",
    [string]$PrivacyPolicyPathOrUrl = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.Drawing

$failures = New-Object System.Collections.Generic.List[string]
$warnings = New-Object System.Collections.Generic.List[string]

function Pass-Check([string]$Message) { Write-Host "[PASS] $Message" -ForegroundColor Green }
function Warn-Check([string]$Message) { Write-Host "[WARN] $Message" -ForegroundColor Yellow; $warnings.Add($Message) }
function Fail-Check([string]$Message) { Write-Host "[FAIL] $Message" -ForegroundColor Red; $failures.Add($Message) }

$resolvedProject = (Resolve-Path $ProjectDir).Path
if ([string]::IsNullOrWhiteSpace($AabPath)) {
    $AabPath = Join-Path $resolvedProject "build\app\outputs\bundle\release\app-release.aab"
}
if ([string]::IsNullOrWhiteSpace($AssetsDir)) {
    $AssetsDir = Join-Path $resolvedProject "play_store_assets"
}

Write-Host "=== 1. Gradle & Manifest Compliance ==="
$ktsPath = Join-Path $resolvedProject "android\app\build.gradle.kts"
$groovyPath = Join-Path $resolvedProject "android\app\build.gradle"
$gradlePath = if (Test-Path $ktsPath) { $ktsPath } elseif (Test-Path $groovyPath) { $groovyPath } else { "" }

if (-not $gradlePath) {
    Fail-Check "Missing android/app/build.gradle(.kts)."
} else {
    $gradle = Get-Content -Path $gradlePath -Raw
    if ($gradle -match 'applicationId\s*=?\s*"([^"]+)"') {
        $appId = $Matches[1]
        if ($appId -match '^com\.example(\.|$)') {
            Fail-Check "applicationId '$appId' uses com.example.* which Google Play rejects."
        } else {
            Pass-Check "applicationId is valid ($appId)."
        }
    } else {
        Fail-Check "Could not parse applicationId in $gradlePath."
    }

    if ($gradle -match 'targetSdk\s*=?\s*(\d+)') {
        $tSdk = [int]$Matches[1]
        if ($tSdk -ge 35) { Pass-Check "targetSdk = $tSdk (>= 35 required by Google Play)." }
        else { Fail-Check "targetSdk = $tSdk is below Google Play minimum API 35." }
    } else {
        Warn-Check "Could not statically verify numeric targetSdk (check flutter.targetSdkVersion)."
    }

    if ($gradle -match 'signingConfig\s*=?\s*signingConfigs\.getByName\("debug"\)|signingConfig\s+signingConfigs\.debug') {
        Fail-Check "Release buildType still references debug signingConfig."
    } else {
        Pass-Check "Release buildType does not use debug signingConfig."
    }

    if ($gradle -match 'isMinifyEnabled\s*=\s*true|minifyEnabled\s+true') {
        Pass-Check "R8/ProGuard shrinking enabled for release builds."
    } else {
        Warn-Check "R8/ProGuard shrinking is not enabled in release buildType."
    }
}

$manifestPath = Join-Path $resolvedProject "android\app\src\main\AndroidManifest.xml"
if (Test-Path $manifestPath) {
    $manifest = Get-Content -Path $manifestPath -Raw
    if ($manifest -match 'android:debuggable\s*=\s*"true"') {
        Fail-Check "AndroidManifest.xml sets android:debuggable=""true""."
    } else {
        Pass-Check "AndroidManifest.xml does not force debuggable=true."
    }

    if ($manifest -match 'android:usesCleartextTraffic\s*=\s*"true"') {
        Warn-Check "AndroidManifest.xml enables usesCleartextTraffic=true (Play Console security warning)."
    }

    $restrictedPerms = @("QUERY_ALL_PACKAGES", "REQUEST_INSTALL_PACKAGES", "MANAGE_EXTERNAL_STORAGE", "READ_SMS", "RECEIVE_SMS", "ACCESS_BACKGROUND_LOCATION")
    foreach ($perm in $restrictedPerms) {
        if ($manifest -match $perm) {
            Warn-Check "Manifest declares restricted permission '$perm' (requires Play Console Policy Declaration)."
        }
    }
}

Write-Host "=== 2. Signed AAB Bundle Checks ==="
if (-not (Test-Path $AabPath)) {
    Fail-Check "Release AAB not found at $AabPath"
} else {
    $aabFile = Get-Item $AabPath
    $sizeMB = [math]::Round($aabFile.Length / 1MB, 2)
    if ($sizeMB -le 200) { Pass-Check "AAB size is $sizeMB MB (<= 200 MB Play Store limit)." }
    else { Fail-Check "AAB size $sizeMB MB exceeds 200 MB Play Store base module limit." }

    $jarsignerCmd = Get-Command jarsigner -ErrorAction SilentlyContinue
    $jarsignerPath = if ($jarsignerCmd) { $jarsignerCmd.Source } elseif ($env:JAVA_HOME) { Join-Path $env:JAVA_HOME "bin\jarsigner.exe" } else { "" }
    if ($jarsignerPath -and (Test-Path $jarsignerPath)) {
        $sig = & $jarsignerPath -verify -verbose -certs $AabPath 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0 -and $sig -match "jar verified" -and $sig -notmatch "CN=Android Debug") {
            Pass-Check "AAB is signed with a valid non-debug upload certificate."
        } else {
            Fail-Check "AAB signature check failed or uses Android Debug certificate."
        }
    } else {
        Warn-Check "jarsigner not found; skipped certificate verification."
    }

    $zip = [System.IO.Compression.ZipFile]::OpenRead($AabPath)
    try {
        $entries = $zip.Entries | Select-Object -ExpandProperty FullName
        $hasManifest = $entries -contains "base/manifest/AndroidManifest.xml"
        if ($hasManifest) { Pass-Check "AAB contains base/manifest/AndroidManifest.xml." }
        else { Fail-Check "AAB missing base/manifest/AndroidManifest.xml." }

        $libEntries = @($entries | Where-Object { $_ -like "base/lib/*" })
        if ($libEntries.Count -gt 0) {
            $hasArm64 = (@($libEntries | Where-Object { $_ -like "base/lib/arm64-v8a/*" })).Count -gt 0
            if ($hasArm64) { Pass-Check "AAB includes 64-bit arm64-v8a native libraries." }
            else { Fail-Check "AAB has native libraries but is missing 64-bit arm64-v8a." }
        }
    }
    finally {
        $zip.Dispose()
    }
}

Write-Host "=== 3. Play Store Assets Checks ==="
$iconPath = Join-Path $AssetsDir "icon_512.png"
if (Test-Path $iconPath) {
    $img = [System.Drawing.Image]::FromFile($iconPath)
    $w = $img.Width; $h = $img.Height
    $img.Dispose()
    $kb = [math]::Round((Get-Item $iconPath).Length / 1KB, 1)
    if ($w -eq 512 -and $h -eq 512 -and $kb -le 1024) {
        Pass-Check "App icon valid: 512x512 PNG ($kb KB <= 1024 KB)."
    } else {
        Fail-Check "App icon invalid: ${w}x${h}, $kb KB (must be 512x512 and <= 1024 KB)."
    }
} else {
    Fail-Check "Missing Play Store icon at $iconPath."
}

$fgPath = Join-Path $AssetsDir "feature_graphic_1024x500.png"
if (Test-Path $fgPath) {
    $img = [System.Drawing.Image]::FromFile($fgPath)
    $w = $img.Width; $h = $img.Height
    $img.Dispose()
    if ($w -eq 1024 -and $h -eq 500) {
        Pass-Check "Feature graphic valid: 1024x500 PNG."
    } else {
        Fail-Check "Feature graphic dimensions ${w}x${h} (must be 1024x500)."
    }
} else {
    Fail-Check "Missing feature graphic at $fgPath."
}

$shotsDir = Join-Path $AssetsDir "screenshots"
$shots = @(Get-ChildItem $shotsDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in ".png", ".jpg", ".jpeg" })
if ($shots.Count -ge 2) {
    $badShot = $false
    foreach ($s in $shots) {
        $img = [System.Drawing.Image]::FromFile($s.FullName)
        $w = $img.Width; $h = $img.Height
        $img.Dispose()
        if ($w -lt 320 -or $h -lt 320 -or $w -gt 3840 -or $h -gt 3840) {
            Fail-Check "Screenshot $($s.Name) dimensions ${w}x${h} out of Play Store bounds (320-3840 px)."
            $badShot = $true
        }
    }
    if (-not $badShot) { Pass-Check "Found $($shots.Count) valid Play Store screenshots." }
} else {
    Fail-Check "Need at least 2 screenshots in $shotsDir."
}

Write-Host "=== 4. Privacy Policy Checks ==="
if (-not [string]::IsNullOrWhiteSpace($PrivacyPolicyPathOrUrl)) {
    $ppText = ""
    if ($PrivacyPolicyPathOrUrl -match '^https://') {
        $resp = Invoke-WebRequest -Uri $PrivacyPolicyPathOrUrl -UseBasicParsing
        if ($resp.StatusCode -eq 200) {
            Pass-Check "Live HTTPS Privacy Policy reachable (HTTP 200)."
            $ppText = $resp.Content
        } else {
            Fail-Check "Privacy Policy URL returned status $($resp.StatusCode)."
        }
    } elseif ($PrivacyPolicyPathOrUrl -match '^http://') {
        Fail-Check "Privacy Policy URL must use HTTPS, not HTTP."
    } elseif (Test-Path $PrivacyPolicyPathOrUrl) {
        $ppText = Get-Content -Path $PrivacyPolicyPathOrUrl -Raw
        Pass-Check "Local Privacy Policy file found: $PrivacyPolicyPathOrUrl"
    } else {
        Fail-Check "Privacy Policy not found at $PrivacyPolicyPathOrUrl"
    }

    if ($ppText) {
        $requiredTerms = @("Privacy Policy", "Data", "Delet", "Children", "Contact")
        $missingTerms = @($requiredTerms | Where-Object { $ppText -notmatch $_ })
        if ($missingTerms.Count -eq 0) {
            Pass-Check "Privacy Policy contains all required Google Play policy sections."
        } else {
            Fail-Check "Privacy Policy missing expected sections: $($missingTerms -join ', ')."
        }
    }
} else {
    Warn-Check "No PrivacyPolicyPathOrUrl provided; skipped Privacy Policy verification."
}

Write-Host ""
Write-Host "=== Summary ==="
Write-Host "Warnings: $($warnings.Count)"
Write-Host "Failures: $($failures.Count)"
if ($failures.Count -gt 0) {
    throw "Play Store compliance audit failed with $($failures.Count) failure(s)."
}
Pass-Check "All technical Google Play Store pre-flight checks passed!"
