<#
.SYNOPSIS
    Initializes git, creates a public GitHub repository, pushes the scripts & docs, and enables GitHub Pages for the Privacy Policy site.
#>
[CmdletBinding()]
param(
    [string]$RepoName = "android-flutter-playstore-kit",
    [string]$Description = "Windows Flutter & Android Play Store (.aab) setup, signing, assets, compliance verifier, and GitHub Pages Privacy Policy kit."
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot
try {
    $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
    $ghPath = if ($ghCmd) { $ghCmd.Source } else { "D:\dev\tools\gh\bin\gh.exe" }
    if (-not (Test-Path $ghPath)) { throw "gh CLI not found." }

    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    $gitPath = if ($gitCmd) { $gitCmd.Source } else { "D:\dev\tools\git\cmd\git.exe" }
    if (-not (Test-Path $gitPath)) { throw "git not found." }

    & $ghPath auth status 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Starting GitHub CLI browser authentication..."
        & $ghPath auth login --hostname github.com --git-protocol https --web
        if ($LASTEXITCODE -ne 0) { throw "GitHub authentication failed." }
    }

    & $ghPath auth setup-git | Out-Host

    $ghUser = (& $ghPath api user --jq ".login").Trim()
    $ghEmail = (& $ghPath api user --jq ".email").Trim()
    if ([string]::IsNullOrWhiteSpace($ghEmail) -or $ghEmail -eq "null") {
        $ghId = (& $ghPath api user --jq ".id").Trim()
        $ghEmail = "$ghId+$ghUser@users.noreply.github.com"
    }

    if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
        & $gitPath init -b main | Out-Host
    }

    $currentName = (& $gitPath config user.name 2>$null)
    if (-not $currentName) { & $gitPath config user.name $ghUser }
    $currentEmail = (& $gitPath config user.email 2>$null)
    if (-not $currentEmail) { & $gitPath config user.email $ghEmail }

    & $gitPath add -A | Out-Host
    $status = & $gitPath status --porcelain
    if ($status) {
        & $gitPath commit -m "Add Windows Flutter Play Store setup, AAB signing, assets, compliance, and privacy policy scripts" | Out-Host
    }

    $hasOrigin = (& $gitPath remote 2>$null) -contains "origin"
    if (-not $hasOrigin) {
        & $ghPath repo create $RepoName --public --description $Description --source . --remote origin --push | Out-Host
    } else {
        & $gitPath push -u origin main | Out-Host
    }

    Write-Host "Enabling GitHub Pages on main (/docs)..."
    $pagesPayload = '{"source":{"branch":"main","path":"/docs"}}'
    $pagesPayload | & $ghPath api -X POST "repos/$ghUser/$RepoName/pages" --input - 2>$null | Out-Host
    if ($LASTEXITCODE -ne 0) {
        $pagesPayload | & $ghPath api -X PUT "repos/$ghUser/$RepoName/pages" --input - | Out-Host
    }

    Write-Host ""
    Write-Host "Repository:     https://github.com/$ghUser/$RepoName"
    Write-Host "Privacy Policy: https://$ghUser.github.io/$RepoName/privacy-policy.html"
}
finally {
    Pop-Location
}
