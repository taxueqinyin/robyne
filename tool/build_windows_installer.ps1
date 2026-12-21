<#
.SYNOPSIS
Builds the Robyne Windows installer (Robyne-Setup-<version>.exe).

.DESCRIPTION
Runs `flutter build windows --release` unless -SkipFlutterBuild is given, then
compiles windows\installer\robyne.iss with Inno Setup 6 into
build\windows\installer\.

The version is read from pubspec.yaml — `version: 1.1.0+3` becomes installer
version 1.1.0 and build number 3 — so a release never has a second version to
bump.

Inno Setup 6 is a build tool, not part of the app, so it is not vendored.
Install it with `winget install --id JRSoftware.InnoSetup -e`, or pass
-IsccPath. A winget install that does not run elevated lands under
%LOCALAPPDATA%\Programs, which is searched here as well.

.EXAMPLE
./tool/build_windows_installer.ps1
#>
[CmdletBinding()]
param(
    # Reuse the existing release folder instead of running a Flutter build.
    [switch]$SkipFlutterBuild,
    # Path to Inno Setup's ISCC.exe; located automatically when omitted.
    [string]$IsccPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot
try {
    # 1. Version, from the single place it is declared.
    $pubspec = Get-Content -Raw -Path (Join-Path $repoRoot 'pubspec.yaml')
    $versionMatch = [regex]::Match($pubspec, '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$')
    if (-not $versionMatch.Success) {
        throw 'pubspec.yaml has no "version: <major>.<minor>.<patch>+<build>" line.'
    }
    $appVersion = $versionMatch.Groups[1].Value
    $appBuild = $versionMatch.Groups[2].Value

    # 2. Release bundle to package.
    if (-not $SkipFlutterBuild) {
        & flutter build windows --release
        if ($LASTEXITCODE -ne 0) {
            throw "flutter build windows --release failed with exit code $LASTEXITCODE."
        }
    }
    $releaseDir = Join-Path $repoRoot 'build\windows\x64\runner\Release'
    if (-not (Test-Path (Join-Path $releaseDir 'robyne.exe'))) {
        throw "No release build at $releaseDir. Run without -SkipFlutterBuild first."
    }
    # A Release folder left behind by a debug run has no AOT snapshot, and the
    # installer would happily ship a build that needs the Flutter SDK to start.
    if (-not (Test-Path (Join-Path $releaseDir 'data\app.so'))) {
        throw "$releaseDir\data\app.so is missing - that folder holds a debug build, not a release one."
    }

    # 3. Inno Setup's command line compiler.
    if (-not $IsccPath) {
        $candidates = @()
        if (${env:ProgramFiles(x86)}) {
            $candidates += Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
        }
        if ($env:ProgramFiles) {
            $candidates += Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'
        }
        if ($env:LOCALAPPDATA) {
            $candidates += Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'
        }
        $IsccPath = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    }
    if (-not $IsccPath) {
        $onPath = Get-Command iscc -ErrorAction SilentlyContinue
        if ($onPath) { $IsccPath = $onPath.Source }
    }
    if (-not $IsccPath) {
        throw 'Inno Setup 6 (ISCC.exe) was not found. Install it with: winget install --id JRSoftware.InnoSetup -e (or pass -IsccPath).'
    }

    # 4. Compile the installer script.
    $outputDir = Join-Path $repoRoot 'build\windows\installer'
    New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
    $iss = Join-Path $repoRoot 'windows\installer\robyne.iss'
    # /Q keeps a successful compile quiet. ChineseSimplified.isl is a partial
    # translation on purpose, and ISCC prints one warning for every message it
    # has to take from Default.isl - around two hundred lines that say nothing
    # is wrong. Errors are still printed and still set a non-zero exit code.
    & $IsccPath `
        /Q `
        "/DSourceDir=$releaseDir" `
        "/DOutputDir=$outputDir" `
        "/DAppVersion=$appVersion" `
        "/DAppBuild=$appBuild" `
        $iss
    if ($LASTEXITCODE -ne 0) {
        throw "ISCC failed with exit code $LASTEXITCODE."
    }

    $setup = Join-Path $outputDir "Robyne-Setup-$appVersion.exe"
    if (-not (Test-Path $setup)) {
        throw "ISCC reported success but $setup does not exist."
    }
    $sizeMb = [math]::Round((Get-Item $setup).Length / 1MB, 1)
    $sha256 = (Get-FileHash -Path $setup -Algorithm SHA256).Hash
    Write-Host "Installer: $setup ($sizeMb MB)"
    Write-Host "SHA-256:   $sha256"
    # Hand the result to a calling workflow step instead of making it derive
    # the file name again.
    if ($env:GITHUB_OUTPUT) {
        "installer=$setup" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8
        "version=$appVersion" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8
    }
}
finally {
    Pop-Location
}
