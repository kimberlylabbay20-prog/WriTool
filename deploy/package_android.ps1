param(
    [string]$ApkPath = "..\app\build\app\outputs\flutter-apk\app-release.apk",
    [string]$OutputDir = "..\artifacts\android"
)

$ErrorActionPreference = "Stop"
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$sourceApk = Join-Path $projectRoot "app\build\app\outputs\flutter-apk\app-release.apk"
$outputPath = Join-Path $projectRoot "artifacts\android"

if (-not (Test-Path -LiteralPath $sourceApk)) {
    throw "Android release APK not found: $sourceApk"
}

New-Item -ItemType Directory -Force -Path $outputPath | Out-Null
$targetApk = Join-Path $outputPath "paraphrase-me-release.apk"
Copy-Item -LiteralPath $sourceApk -Destination $targetApk -Force

$hash = (Get-FileHash -LiteralPath $targetApk -Algorithm SHA256).Hash
Set-Content -LiteralPath "$targetApk.sha256" -Value "$hash  $(Split-Path -Leaf $targetApk)" -Encoding ASCII

Write-Output $targetApk
Write-Output "$targetApk.sha256"
