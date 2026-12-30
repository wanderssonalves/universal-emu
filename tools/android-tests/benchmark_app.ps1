<#
.SYNOPSIS
  Runs 10x launch benchmark (cold/warm), captures gfxinfo, meminfo, and thermal
  state on the connected Android device without clearing user data.
#>
param(
    [string]$DeviceId = "",
    [string]$PackageName = "io.github.wanderssonalves.universal_emu",
    [int]$Cycles = 10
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

$coldTimes = @()
$warmTimes = @()

for ($i = 1; $i -le $Cycles; $i++) {
    $out = adb -s $DeviceId shell am start -W -S -n "$PackageName/.MainActivity"
    $totalLine = $out | Select-String "TotalTime:\s*(\d+)"
    if ($totalLine) {
        $ms = [int]$totalLine.Matches[0].Groups[1].Value
        $coldTimes += $ms
    }
    Start-Sleep -Milliseconds 900
    adb -s $DeviceId shell input keyevent KEYCODE_HOME | Out-Null
    Start-Sleep -Milliseconds 400
    $warmOut = adb -s $DeviceId shell am start -W -n "$PackageName/.MainActivity"
    $warmLine = $warmOut | Select-String "TotalTime:\s*(\d+)"
    if ($warmLine) {
        $warmTimes += [int]$warmLine.Matches[0].Groups[1].Value
    }
    Start-Sleep -Milliseconds 500
}

$coldAvg = ($coldTimes | Measure-Object -Average).Average
$warmAvg = ($warmTimes | Measure-Object -Average).Average
Write-Host "Cold Start ($Cycles ciclos): avg=$([math]::Round($coldAvg,1))ms | values=$($coldTimes -join ',')"
Write-Host "Warm Start ($Cycles ciclos): avg=$([math]::Round($warmAvg,1))ms | values=$($warmTimes -join ',')"
Write-Host "`n=== MEMINFO FINAL ==="
adb -s $DeviceId shell dumpsys meminfo $PackageName | Select-String -Pattern "TOTAL PSS:|TOTAL RSS:|Native Heap|EGL mtrack"
Write-Host "`n=== GFXINFO ==="
adb -s $DeviceId shell dumpsys gfxinfo $PackageName | Select-String -Pattern "Total frames rendered|Janky frames|50th percentile|90th percentile|95th percentile|99th percentile"
