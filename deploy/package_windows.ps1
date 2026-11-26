param(
    [string]$BuildDir = "..\app\build\windows\x64\runner\Release",
    [string]$OutputDir = "..\artifacts\windows"
)

$ErrorActionPreference = "Stop"
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$buildPath = Join-Path $projectRoot "app\build\windows\x64\runner\Release"
$packageRoot = Join-Path $projectRoot "artifacts\windows\paraphrase-me-windows-x64"
$zipPath = Join-Path $projectRoot "artifacts\windows\paraphrase-me-windows-x64.zip"

if (-not (Test-Path -LiteralPath $buildPath)) {
    throw "Windows release build not found: $buildPath"
}

New-Item -ItemType Directory -Force -Path $packageRoot | Out-Null
Copy-Item -Path (Join-Path $buildPath "*") -Destination $packageRoot -Recurse -Force
Compress-Archive -Path $packageRoot -DestinationPath $zipPath -Force

$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
Set-Content -LiteralPath "$zipPath.sha256" -Value "$hash  $(Split-Path -Leaf $zipPath)" -Encoding ASCII

Write-Output $packageRoot
Write-Output $zipPath
Write-Output "$zipPath.sha256"
