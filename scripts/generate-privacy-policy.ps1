<#
.SYNOPSIS
    Generates an app-specific, Google Play compliant Privacy Policy & Data Deletion HTML page under docs/<AppSlug>/.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AppName,

    [Parameter(Mandatory = $true)]
    [string]$PackageId,

    [Parameter(Mandatory = $true)]
    [string]$DeveloperName,

    [Parameter(Mandatory = $true)]
    [string]$ContactEmail,

    [string]$AppSlug = "",
    [switch]$UsesFirebaseAnalytics,
    [switch]$UsesAdMob,
    [switch]$UsesCrashlytics,
    [switch]$HasUserAccounts,
    [string]$EffectiveDate = (Get-Date -Format "yyyy-MM-dd")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($AppSlug)) {
    $AppSlug = ($AppName.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $repoRoot "docs\$AppSlug"
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

$thirdPartyItems = New-Object System.Collections.Generic.List[string]
$thirdPartyItems.Add('<li><strong>Google Play Services</strong> &mdash; core Android distribution, security, and platform services (<a href="https://policies.google.com/privacy" rel="noopener noreferrer">Google Privacy Policy</a>).</li>')

if ($UsesFirebaseAnalytics) {
    $thirdPartyItems.Add('<li><strong>Google Analytics for Firebase</strong> &mdash; aggregated usage and performance diagnostics (<a href="https://firebase.google.com/support/privacy" rel="noopener noreferrer">Firebase Privacy</a>).</li>')
}
if ($UsesCrashlytics) {
    $thirdPartyItems.Add('<li><strong>Firebase Crashlytics</strong> &mdash; crash logs and stack traces to improve app stability (<a href="https://firebase.google.com/support/privacy" rel="noopener noreferrer">Firebase Privacy</a>).</li>')
}
if ($UsesAdMob) {
    $thirdPartyItems.Add('<li><strong>Google AdMob</strong> &mdash; advertising delivery and measurement (<a href="https://support.google.com/admob/answer/6128543" rel="noopener noreferrer">AdMob Privacy</a>).</li>')
}

$dataCollectionParagraph = if ($HasUserAccounts -or $UsesFirebaseAnalytics -or $UsesAdMob -or $UsesCrashlytics) {
    "Depending on the features you use, $AppName may process limited technical diagnostics (such as device model, OS version, crash logs, or advertising identifiers)" +
    ($(if ($HasUserAccounts) { " and account details you explicitly provide (such as email address or profile identifier)" } else { "" })) +
    ". We do not sell your personal data."
} else {
    "$AppName operates without mandatory user accounts and does not collect, sell, or transmit your personal data to external developer servers. Any preferences or content you create inside the app remain stored locally on your Android device."
}

$accountDeletionSection = if ($HasUserAccounts) {
    "<p>You may delete your account and associated server-side data at any time from inside the app settings or by emailing <a href=""mailto:$ContactEmail"">$ContactEmail</a> with the subject <code>Data Deletion Request - $AppName</code>. Verified requests are completed within 30 days.</p>"
} else {
    "<p>$AppName does not create developer-hosted user accounts. You can remove all locally stored app data at any time via Android Settings &rarr; Apps &rarr; $AppName &rarr; Storage &rarr; Clear storage, or by uninstalling the app. For any support inquiries, email <a href=""mailto:$ContactEmail"">$ContactEmail</a>.</p>"
}

$thirdPartyHtml = ($thirdPartyItems -join "`n      ")

$privacyHtml = @"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Privacy Policy - $AppName</title>
  <style>
    body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif; background: #f8fafc; color: #1e293b; line-height: 1.7; }
    .container { max-width: 840px; margin: 2rem auto; background: #fff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 2rem 2.25rem; }
    h1 { margin-top: 0; color: #0f172a; }
    h2 { margin-top: 1.75rem; color: #0f172a; font-size: 1.15rem; border-bottom: 1px solid #e2e8f0; padding-bottom: 0.35rem; }
    .meta { color: #475569; font-size: 0.95rem; }
  </style>
</head>
<body>
  <div class="container">
    <h1>Privacy Policy for $AppName</h1>
    <p class="meta">
      <strong>Developer:</strong> $DeveloperName<br />
      <strong>Package ID:</strong> <code>$PackageId</code><br />
      <strong>Effective Date:</strong> $EffectiveDate<br />
      <strong>Contact Email:</strong> <a href="mailto:$ContactEmail">$ContactEmail</a>
    </p>

    <h2>1. Overview</h2>
    <p>
      This Privacy Policy explains how <strong>$DeveloperName</strong> ("we", "us", or "our") handles information
      when you use the <strong>$AppName</strong> Android application (<code>$PackageId</code>).
    </p>

    <h2>2. Data Collection and Usage</h2>
    <p>$dataCollectionParagraph</p>

    <h2>3. Third-Party Services</h2>
    <ul>
      $thirdPartyHtml
    </ul>

    <h2>4. Data Security and Retention</h2>
    <p>
      Any network communication uses encrypted HTTPS/TLS connections. Local app data is protected by Android's
      application sandbox and retained only until you clear app storage or uninstall the app.
    </p>

    <h2>5. Data Deletion</h2>
    $accountDeletionSection
    <p>See also our dedicated <a href="./data-deletion.html">Data Deletion Instructions</a>.</p>

    <h2>6. Children's Privacy</h2>
    <p>
      $AppName does not knowingly collect personal information from children under 13 (or the minimum digital
      consent age in your region). If you believe a child has submitted personal data, contact us at
      <a href="mailto:$ContactEmail">$ContactEmail</a> and we will promptly remove it.
    </p>

    <h2>7. Your Rights</h2>
    <p>
      Depending on your jurisdiction (such as GDPR in the EEA/UK or CCPA/CPRA in California), you may request
      access to, correction of, or deletion of personal data by contacting us at
      <a href="mailto:$ContactEmail">$ContactEmail</a>.
    </p>

    <h2>8. Policy Updates</h2>
    <p>
      We may update this Privacy Policy periodically. Updates take effect when published on this page with an
      updated Effective Date.
    </p>

    <h2>9. Contact</h2>
    <p>
      Questions about this Privacy Policy can be directed to <strong>$DeveloperName</strong> at
      <a href="mailto:$ContactEmail">$ContactEmail</a>.
    </p>
  </div>
</body>
</html>
"@

$deletionHtml = @"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Data Deletion - $AppName</title>
  <style>
    body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif; background: #f8fafc; color: #1e293b; line-height: 1.7; }
    .container { max-width: 800px; margin: 2rem auto; background: #fff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 2rem 2.25rem; }
    h1 { margin-top: 0; color: #0f172a; }
  </style>
</head>
<body>
  <div class="container">
    <h1>Data Deletion Instructions for $AppName</h1>
    <p><strong>Developer:</strong> $DeveloperName | <strong>Package:</strong> <code>$PackageId</code></p>
    $accountDeletionSection
    <p><a href="./privacy-policy.html">&larr; Back to Privacy Policy</a></p>
  </div>
</body>
</html>
"@

Set-Content -Path (Join-Path $outDir "privacy-policy.html") -Value $privacyHtml -Encoding UTF8
Set-Content -Path (Join-Path $outDir "data-deletion.html") -Value $deletionHtml -Encoding UTF8

Write-Host "Created privacy policy: $outDir\privacy-policy.html"
Write-Host "Created data deletion page: $outDir\data-deletion.html"
