<#
.SYNOPSIS
    Scaffolds a Google Play Store compliant Flutter Android app with release signing, API 35+, R8 shrinking, assets, and privacy policy.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AppName,

    [Parameter(Mandatory = $true)]
    [string]$OrgDomain,

    [Parameter(Mandatory = $true)]
    [string]$TargetDir,

    [Parameter(Mandatory = $true)]
    [string]$DeveloperName,

    [Parameter(Mandatory = $true)]
    [string]$ContactEmail,

    [string]$ProjectSlug = "",
    [string]$Tagline = "Fast, private, and built for Android",
    [int]$TargetSdk = 36,
    [int]$MinSdk = 24
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ($OrgDomain -match '^com\.example(\.|$)') {
    throw "Google Play rejects 'com.example.*' package IDs. Provide your own reverse-domain OrgDomain (e.g. com.yourstudio)."
}

if ([string]::IsNullOrWhiteSpace($ProjectSlug)) {
    $ProjectSlug = ($AppName.ToLowerInvariant() -replace '[^a-z0-9]+', '_').Trim('_')
}
$dashedSlug = $ProjectSlug.Replace('_', '-')
$packageId = "$OrgDomain.$ProjectSlug"

$flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
if (-not $flutterCmd) {
    throw "flutter not found in PATH. Run scripts/setup-windows-pc.ps1 first."
}

if (Test-Path $TargetDir) {
    throw "Target directory already exists: $TargetDir"
}

Write-Host "=== 1. Creating Flutter project ($packageId) ==="
& $flutterCmd.Source create --org $OrgDomain --project-name $ProjectSlug --platforms=android $TargetDir | Out-Host
if ($LASTEXITCODE -ne 0) { throw "flutter create failed." }

Write-Host "=== 2. Generating release upload keystore ==="
& (Join-Path $PSScriptRoot "new-keystore.ps1") -AppSlug $dashedSlug -CommonName $DeveloperName -Organization $DeveloperName | Out-Host
$userKeyProps = Join-Path $env:USERPROFILE ".android-keystores\$dashedSlug\key.properties"
Copy-Item -Path $userKeyProps -Destination (Join-Path $TargetDir "android\key.properties") -Force

Write-Host "=== 3. Configuring Play-Store-ready Gradle & ProGuard ==="
$gradlePropsPath = Join-Path $TargetDir "android\gradle.properties"
if (Test-Path $gradlePropsPath) {
    $gp = Get-Content -Path $gradlePropsPath -Raw
    $gp = $gp -replace 'org\.gradle\.jvmargs=.*', 'org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=768m -XX:+HeapDumpOnOutOfMemoryError'
    if ($gp -notmatch 'kotlin\.daemon\.jvmargs') {
        $gp += "`nkotlin.daemon.jvmargs=-Xmx768m`nkotlin.incremental=false`n"
    }
    Set-Content -Path $gradlePropsPath -Value $gp -Encoding UTF8
}

$proguardPath = Join-Path $TargetDir "android\app\proguard-rules.pro"
Set-Content -Path $proguardPath -Value @"
# Keep Flutter & plugin classes cleanly
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }

# Flutter embedding optional Play Core deferred components
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
"@ -Encoding UTF8

$ktsPath = Join-Path $TargetDir "android\app\build.gradle.kts"
$groovyPath = Join-Path $TargetDir "android\app\build.gradle"

if (Test-Path $ktsPath) {
    $ktsContent = @"
import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "$packageId"
    compileSdk = $TargetSdk
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "$packageId"
        minSdk = $MinSdk
        targetSdk = $TargetSdk
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (!keystorePropertiesFile.exists()) {
                throw GradleException("Missing android/key.properties for release signing. Run scripts/new-keystore.ps1.")
            }
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = file(keystoreProperties.getProperty("storeFile"))
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
"@
    Set-Content -Path $ktsPath -Value $ktsContent -Encoding UTF8
} elseif (Test-Path $groovyPath) {
    $groovyContent = @"
plugins {
    id "com.android.application"
    id "kotlin-android"
    id "dev.flutter.flutter-gradle-plugin"
}

def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "$packageId"
    compileSdk = $TargetSdk
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    defaultConfig {
        applicationId = "$packageId"
        minSdk = $MinSdk
        targetSdk = $TargetSdk
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        release {
            if (!keystorePropertiesFile.exists()) {
                throw new GradleException("Missing android/key.properties for release signing.")
            }
            keyAlias keystoreProperties["keyAlias"]
            keyPassword keystoreProperties["keyPassword"]
            storeFile file(keystoreProperties["storeFile"])
            storePassword keystoreProperties["storePassword"]
        }
    }

    buildTypes {
        release {
            signingConfig signingConfigs.release
            minifyEnabled true
            shrinkResources true
            proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"
        }
    }
}

flutter {
    source = "../.."
}
"@
    Set-Content -Path $groovyPath -Value $groovyContent -Encoding UTF8
}

$manifestPath = Join-Path $TargetDir "android\app\src\main\AndroidManifest.xml"
if (Test-Path $manifestPath) {
    $manifest = Get-Content -Path $manifestPath -Raw
    $manifest = $manifest -replace 'android:label="[^"]*"', "android:label=""$AppName"""
    Set-Content -Path $manifestPath -Value $manifest -Encoding UTF8
}

$gitignorePath = Join-Path $TargetDir ".gitignore"
Add-Content -Path $gitignorePath -Value "`n# Android release signing secrets`nandroid/key.properties`n*.jks`n*.keystore`n*.pepk`n"

Write-Host "=== 4. Generating Play Store graphics assets ==="
$assetsDir = Join-Path $TargetDir "play_store_assets"
& (Join-Path $PSScriptRoot "generate-play-assets.ps1") -AppName $AppName -Tagline $Tagline -OutDir $assetsDir | Out-Host

Write-Host "=== 5. Generating Privacy Policy page ==="
& (Join-Path $PSScriptRoot "generate-privacy-policy.ps1") `
    -AppName $AppName `
    -PackageId $packageId `
    -DeveloperName $DeveloperName `
    -ContactEmail $ContactEmail `
    -AppSlug $dashedSlug | Out-Host

Write-Host ""
Write-Host "Play-Store-ready Flutter app created at: $TargetDir"
Write-Host "Next step: Run scripts/build-release-aab.ps1 -ProjectDir `"$TargetDir`""
