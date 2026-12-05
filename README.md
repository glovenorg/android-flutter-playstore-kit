# Windows Flutter & Google Play Store App Factory

Complete PowerShell + Python automation toolkit to prepare a Windows 10/11 PC for building **Google Play Store ready Flutter Android apps**, generating **signed `.aab` App Bundles**, producing **Play Store graphics assets**, publishing **Google-Play-compliant Privacy Policy & Data Deletion pages** via GitHub Pages, and running automated pre-flight compliance checks.

## What Is Included

| File | Purpose |
| --- | --- |
| `scripts/setup-windows-pc.ps1` | Installs portable Temurin JDK 17, GitHub CLI, PortableGit, Python 3.12 + Pillow, Android SDK CLI tools (`API 36`, `NDK 28.2.13676358`), and latest stable Flutter SDK on `D:\` (no UAC/admin required), sets environment variables, configures 8 GB-safe Gradle JVM settings, and accepts Android licenses. |
| `scripts/new-keystore.ps1` | Generates an RSA-2048 PKCS12 upload keystore (`upload-keystore.jks`) and `key.properties` **outside** git repositories under `%USERPROFILE%\.android-keystores\<app-slug>\`. |
| `scripts/new-playstore-app.ps1` | Scaffolds a new Flutter Android project with a valid non-`com.example.*` package ID, `compileSdk = 36`, `targetSdk = 36`, `minSdk = 24`, release signing wired to `key.properties`, R8/ProGuard shrinking, Play Store graphics, and an app-specific Privacy Policy page. |
| `scripts/build-release-aab.ps1` | Runs `flutter pub get`, `flutter analyze`, `flutter test`, builds a signed release `.aab`, verifies the certificate with `jarsigner` (rejecting debug keys), and prints size & SHA-256. |
| `scripts/generate_play_assets.py` / `.ps1` | Generates Google Play Store graphics: `icon_512.png` (512×512), `feature_graphic_1024x500.png` (1024×500), and framed phone/tablet screenshots. |
| `scripts/generate-privacy-policy.ps1` | Creates app-specific `docs/<app-slug>/privacy-policy.html` and `data-deletion.html` pages ready for GitHub Pages. |
| `scripts/verify-playstore-compliance.ps1` | Audits Gradle config, `AndroidManifest.xml`, signed `.aab` (size, 64-bit `arm64-v8a`, non-debug cert), Play Store image dimensions, and Privacy Policy URL/HTML. |
| `scripts/publish-github.ps1` | Authenticates `gh` if needed, commits the repository, creates the public GitHub repo, pushes `main`, and enables GitHub Pages from `/docs`. |
| `docs/` | GitHub Pages site hosting the Privacy Policy and Data Deletion pages over HTTPS. |

## Quick Start

### 1. Bootstrap a Windows PC

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup-windows-pc.ps1
```

### 2. Scaffold a Play-Store-Ready Flutter App

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\new-playstore-app.ps1 `
  -AppName "My Utility App" `
  -OrgDomain "com.mystudio" `
  -TargetDir "D:\projects\my_utility_app" `
  -DeveloperName "My Studio" `
  -ContactEmail "support@example.com"
```

### 3. Build & Verify the Signed `.aab`

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\build-release-aab.ps1 -ProjectDir "D:\projects\my_utility_app"

powershell -ExecutionPolicy Bypass -File .\scripts\verify-playstore-compliance.ps1 `
  -ProjectDir "D:\projects\my_utility_app" `
  -PrivacyPolicyPathOrUrl ".\docs\my-utility-app\privacy-policy.html"
```

### 4. Publish Scripts & Privacy Policy on GitHub Pages

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\publish-github.ps1 -RepoName "android-flutter-playstore-kit"
```

When creating new apps, commit and push `docs/<app-slug>/`, then use the live HTTPS URL:
`https://<your-github-username>.github.io/<repo-name>/<app-slug>/privacy-policy.html`

## Google Play Store Submission Checklist (Developer Account Steps)

Automated scripts guarantee the **technical** requirements (signed `.aab`, non-debug upload key, `targetSdk >= 35`, 64-bit `arm64-v8a`, asset dimensions, HTTPS privacy policy). In Google Play Console, you must also complete:

1. **Identity & Account Verification** (D-U-N-S or personal ID verification in Play Console).
2. **Closed Testing (Personal accounts created after Nov 2023)**: 12+ testers opted in continuously for 14 days before Production access is unlocked.
3. **App Content Declarations**: Accurate **Data Safety** form (matching your Privacy Policy), **Content Rating (IARC)**, **Target Audience**, **Ads declaration**, and **App Access** test credentials if login is required.
4. **Real Screenshots**: Replace placeholder screenshots in `play_store_assets/screenshots/` with genuine captures of your app before final submission (`-Capture1Path` / `-Capture2Path` in `generate-play-assets.ps1`).
5. **Back Up Your Upload Keystore**: Never commit `%USERPROFILE%\.android-keystores\` to GitHub; back it up to encrypted offline/cloud storage.
