<#
.SYNOPSIS
    Automated installer and manager for Antigravity-Hans (Windows x64).

.DESCRIPTION
    Downloads the latest official release of yuexps/Antigravity-Hans from GitHub,
    verifies its SHA-256 checksum against SHA256SUMS, and configures either:
      - Shortcut  (default): zero-daemon desktop shortcut mode
      - Service            : login auto-start background daemon mode
      - Update             : stop running monitor and update binary in place
      - Uninstall          : uninstall daemon service and remove local install dir

.EXAMPLE
    .\scripts\install-antigravity-hans.ps1
    .\scripts\install-antigravity-hans.ps1 -Mode Shortcut
    .\scripts\install-antigravity-hans.ps1 -Mode Service
    .\scripts\install-antigravity-hans.ps1 -Mode Update
    .\scripts\install-antigravity-hans.ps1 -Mode Uninstall
#>

[CmdletBinding()]
param(
    [ValidateSet("Shortcut", "Service", "Update", "Uninstall")]
    [string]$Mode = "Shortcut"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# --- Constants ---
$REPO_OWNER = "yuexps"
$REPO_NAME = "Antigravity-Hans"
$ASSET_NAME = "antigravity-hans-windows-amd64.exe"
$CHECKSUM_FILE = "SHA256SUMS"
$INSTALL_DIR = Join-Path $env:LOCALAPPDATA "Programs\antigravity-hans"
$EXE_PATH = Join-Path $INSTALL_DIR "antigravity-hans.exe"
$SUM_PATH = Join-Path $INSTALL_DIR $CHECKSUM_FILE
$API_LATEST_URL = "https://api.github.com/repos/$REPO_OWNER/$REPO_NAME/releases/latest"
$HTTP_HEADERS = @{ "User-Agent" = "antigravity-zh-setup-installer" }

function Get-LatestReleaseTag {
    try {
        $releaseInfo = Invoke-RestMethod -Uri $API_LATEST_URL -Headers $HTTP_HEADERS -TimeoutSec 15
    }
    catch {
        throw "Failed to query latest release from $API_LATEST_URL : $($_.Exception.Message)"
    }

    if ([string]::IsNullOrWhiteSpace($releaseInfo.tag_name)) {
        throw "GitHub API response did not contain a valid tag_name."
    }
    return $releaseInfo.tag_name
}

function Install-VerifiedBinary {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ReleaseTag
    )

    New-Item -ItemType Directory -Path $INSTALL_DIR -Force | Out-Null

    $baseDownloadUrl = "https://github.com/$REPO_OWNER/$REPO_NAME/releases/download/$ReleaseTag"
    $tempExePath = "$EXE_PATH.download"

    Write-Host "[1/3] Downloading $ASSET_NAME ($ReleaseTag)..." -ForegroundColor Cyan
    try {
        Invoke-WebRequest -Uri "$baseDownloadUrl/$ASSET_NAME" -OutFile $tempExePath -Headers $HTTP_HEADERS -UseBasicParsing
        Invoke-WebRequest -Uri "$baseDownloadUrl/$CHECKSUM_FILE" -OutFile $SUM_PATH -Headers $HTTP_HEADERS -UseBasicParsing
    }
    catch {
        if (Test-Path $tempExePath) { Remove-Item $tempExePath -Force -ErrorAction SilentlyContinue }
        throw "Download failed for release $ReleaseTag : $($_.Exception.Message)"
    }

    Write-Host "[2/3] Verifying SHA-256 checksum..." -ForegroundColor Cyan
    $actualHash = (Get-FileHash -Path $tempExePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $matchedLine = Get-Content -Path $SUM_PATH | Where-Object { $_ -match [regex]::Escape($ASSET_NAME) } | Select-Object -First 1

    if ([string]::IsNullOrWhiteSpace($matchedLine) -or ($matchedLine -notmatch "^$actualHash\s")) {
        Remove-Item $tempExePath -Force -ErrorAction SilentlyContinue
        throw "SHA-256 verification failed. Actual=$actualHash, ExpectedLine=$matchedLine"
    }

    Move-Item -Path $tempExePath -Destination $EXE_PATH -Force
    Write-Host "      SHA-256 verified OK: $actualHash" -ForegroundColor Green
}

function Stop-RunningMonitor {
    if (-not (Test-Path $EXE_PATH)) {
        return
    }
    try {
        & $EXE_PATH --stop | Out-Null
    }
    catch {
        Write-Warning "Ignoring --stop error (monitor may not be running): $($_.Exception.Message)"
    }
}

function Invoke-Main {
    if ($Mode -eq "Uninstall") {
        Write-Host "[Uninstall] Removing Antigravity-Hans service and files..." -ForegroundColor Yellow
        if (Test-Path $EXE_PATH) {
            & $EXE_PATH --service uninstall
            Stop-RunningMonitor
        }
        if (Test-Path $INSTALL_DIR) {
            Remove-Item -Path $INSTALL_DIR -Recurse -Force
        }
        Write-Host "[Done] Uninstalled cleanly. You can also remove the desktop shortcut if present." -ForegroundColor Green
        return
    }

    $latestTag = Get-LatestReleaseTag
    Stop-RunningMonitor
    Install-VerifiedBinary -ReleaseTag $latestTag

    Write-Host "[3/3] Applying mode: $Mode..." -ForegroundColor Cyan
    if ($Mode -eq "Shortcut") {
        & $EXE_PATH --service uninstall
        & $EXE_PATH --shortcut --app
        Write-Host "[Done] Desktop Chinese shortcut created (zero daemon, zero auto-start)." -ForegroundColor Green
        Write-Host "Tip: Right-click Antigravity tray icon -> Quit, then launch via the new Chinese shortcut." -ForegroundColor Yellow
        return
    }

    if ($Mode -eq "Service") {
        & $EXE_PATH --service install --app
        & $EXE_PATH --service status
        Write-Host "[Done] Background daemon service installed." -ForegroundColor Green
        return
    }

    Write-Host "[Done] Updated Antigravity-Hans to $latestTag at $EXE_PATH." -ForegroundColor Green
}

Invoke-Main
