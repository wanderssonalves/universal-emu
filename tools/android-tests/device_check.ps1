<#
.SYNOPSIS
  Detects the active Motorola/Android device over ADB and collects hardware,
  thermal, battery, display, and installed APK diagnostics.
#>
param(
    [string]$DeviceId = "",
    [string]$PackageName = "io.github.wanderssonalves.universal_emu"
)

$ErrorActionPreference = "Stop"

if (-not $DeviceId) {
    $lines = adb devices | Select-String "^\S+\s+device$"
    if (-not $lines) {
        Write-Error "Nenhum dispositivo Android ativo encontrado via ADB."
        exit 1
    }
    $DeviceId = ($lines[0].Line -split "\s+")[0].Trim()
}

Write-Host "Dispositivo selecionado: $DeviceId"
Write-Host "=== HARDWARE & SO ==="
adb -s $DeviceId shell "getprop ro.product.manufacturer; getprop ro.product.model; getprop ro.build.version.release; getprop ro.build.version.sdk; getprop ro.soc.model; getprop ro.hardware.vulkan; wm size; wm density"

Write-Host "`n=== BATERIA & TERMICO ==="
adb -s $DeviceId shell "dumpsys battery | grep -E 'level|temperature|status'; dumpsys thermalservice | grep -E 'Thermal Status|mName=skin|mName=battery|mName=CPU0|mName=GPU0' | head -n 10"

Write-Host "`n=== MEMORIA ==="
adb -s $DeviceId shell "dumpsys meminfo | grep -E 'Total RAM|Free RAM|Used RAM'"

Write-Host "`n=== APK INSTALADO ==="
adb -s $DeviceId shell "dumpsys package $PackageName | grep -E 'versionCode|versionName|dataDir|primaryCpuAbi'"
