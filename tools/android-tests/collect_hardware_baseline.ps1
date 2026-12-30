<#
.SYNOPSIS
  Collects real hardware, CPU topology, GPU/GLES/Vulkan, RAM, thermal, battery,
  and installed package metadata from any connected Android device via ADB.
  Zero hardcoded coordinates, zero root, zero mutation of device settings.
#>
param(
    [string]$DeviceId = "",
    [string]$PackageName = "io.github.wanderssonalves.universal_emu",
    [string]$OutputJson = ""
)

$ErrorActionPreference = "Stop"

if (-not $DeviceId) {
    $lines = adb devices | Select-String "^\S+\s+device$"
    if (-not $lines) {
        Write-Error "Nenhum dispositivo Android ativo encontrado."
        exit 1
    }
    $DeviceId = ($lines[0].Line -split "\s+")[0].Trim()
}

function AdbShell([string]$cmd) {
    return (adb -s $DeviceId shell $cmd 2>$null | Out-String).Trim()
}

$model = AdbShell "getprop ro.product.model"
$manufacturer = AdbShell "getprop ro.product.manufacturer"
$androidRelease = AdbShell "getprop ro.build.version.release"
$sdkInt = [int](AdbShell "getprop ro.build.version.sdk")
$abi = AdbShell "getprop ro.product.cpu.abi"
$socModel = AdbShell "getprop ro.soc.model"
$glesVer = AdbShell "getprop ro.opengles.version"
$memTotalLine = AdbShell "grep MemTotal /proc/meminfo"
$memAvailLine = AdbShell "grep MemAvailable /proc/meminfo"
$memTotalKb = if ($memTotalLine -match "(\d+)") { [int]$Matches[1] } else { 0 }
$memAvailKb = if ($memAvailLine -match "(\d+)") { [int]$Matches[1] } else { 0 }
$cpuCount = [int](AdbShell "nproc")
$maxFreqs = AdbShell "cat /sys/devices/system/cpu/cpu*/cpufreq/cpuinfo_max_freq 2>/dev/null"
$wmSize = AdbShell "wm size"
$wmDensity = AdbShell "wm density"
$thermalOut = AdbShell "dumpsys thermalservice | grep -i 'Thermal Status' | head -n 3"
$batteryOut = AdbShell "dumpsys battery | grep -E 'level:|temperature:'"
$pkgVer = AdbShell "dumpsys package $PackageName | grep -E 'versionCode|versionName' | head -n 3"

$snapshot = [ordered]@{
    timestampUtc = (Get-Date).ToUniversalTime().ToString("o")
    deviceId = $DeviceId
    manufacturer = $manufacturer
    model = $model
    androidRelease = $androidRelease
    sdkInt = $sdkInt
    primaryAbi = $abi
    socModel = $socModel
    glesVersionHex = $glesVer
    cpuCores = $cpuCount
    cpuMaxFreqsKhz = ($maxFreqs -split "\r?\n" | Where-Object { $_ -match "^\d+$" } | ForEach-Object { [int]$_ })
    memTotalMb = [math]::Round($memTotalKb / 1024.0, 1)
    memAvailableMb = [math]::Round($memAvailKb / 1024.0, 1)
    displaySize = $wmSize
    displayDensity = $wmDensity
    thermalSummary = $thermalOut
    batterySummary = $batteryOut
    packageVersion = $pkgVer
}

$json = $snapshot | ConvertTo-Json -Depth 5
Write-Output $json

if ($OutputJson) {
    $dir = Split-Path -Parent $OutputJson
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    Set-Content -Path $OutputJson -Value $json -Encoding UTF8
}
