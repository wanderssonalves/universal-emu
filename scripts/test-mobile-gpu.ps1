param(
    [string]$Device = "",
    [switch]$ClearLogs
)

$ErrorActionPreference = "Stop"

$sdkAdb = Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
$adbCmd = Get-Command adb -ErrorAction SilentlyContinue
$adb = if ($adbCmd) { $adbCmd.Source } elseif (Test-Path $sdkAdb) { $sdkAdb } else { $null }

if (-not $adb) {
    Write-Host "ERROR: adb not found in PATH or $sdkAdb" -ForegroundColor Red
    exit 1
}

Write-Host "=== Universal Emu - Real-Device Android GPU & Mobile Validation ===" -ForegroundColor Cyan

$rawDevices = & $adb devices
$onlineDevices = @(
    $rawDevices |
        Where-Object { $_ -match "^(\S+)\s+device$" } |
        ForEach-Object { $Matches[1] }
)

if ($onlineDevices.Count -eq 0) {
    Write-Host "No online Android devices found via 'adb devices'." -ForegroundColor Yellow
    $rawDevices | ForEach-Object { Write-Host "  $_" }
    Write-Host "Connect a device with USB debugging enabled and re-run this script." -ForegroundColor Yellow
    exit 1
}

$targetDevice = if ($Device) { $Device } else { $onlineDevices[0] }
$model = (& $adb -s $targetDevice shell getprop ro.product.model 2>$null | Out-String).Trim()
$androidVer = (& $adb -s $targetDevice shell getprop ro.build.version.release 2>$null | Out-String).Trim()
Write-Host "Target device: $targetDevice ($model, Android $androidVer)" -ForegroundColor Green
Write-Host ""

Write-Host "--- 2-Minute Real-Device Validation Checklist ---" -ForegroundColor Cyan
Write-Host " (a) 3D Core (mupen64plus_next / ppsspp):" -ForegroundColor White
Write-Host "     Launch a 3D ROM and confirm 'android_egl: initialized' logs GL_VENDOR/GL_RENDERER/GL_VERSION"
Write-Host "     with clean rendering (no FBO incomplete errors or black screen)."
Write-Host " (b) GLSL Shaders (crt, lcd_grid, sharp_bilinear <-> crisp):" -ForegroundColor White
Write-Host "     Toggle all 3 shaders and return to Crisp; verify zero black-frame flash and crisp HiDPI output."
Write-Host " (c) SAF ROM Import (progress & cancel):" -ForegroundColor White
Write-Host "     Import a folder via Android SAF, confirm live progress updates and clean cancellation."
Write-Host " (d) RetroAchievements Keystore v2 Login:" -ForegroundColor White
Write-Host "     Log in to RA, force-close and reopen the app, and confirm session persists via Keystore v2."
Write-Host ""
Write-Host "Streaming filtered logcat (UniversalEmu, EGL, libretro_host, Flutter). Press Ctrl+C to stop." -ForegroundColor Green

$adbArgs = @("-s", $targetDevice)
if ($ClearLogs) {
    & $adb @adbArgs logcat -c
}

& $adb @adbArgs logcat -v time UniversalEmu:V libretro_host:V EGL:V Flutter:V flutter:V *:S
