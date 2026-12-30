<#
.SYNOPSIS
  Executes N non-destructive open/close app lifecycle cycles on any connected
  Android device, recording TOTAL PSS, Native Heap, EGL mtrack, and thermal
  status per cycle to detect progressive memory leaks.
  Aborts automatically if thermal status >= 3 (Severe) or battery temp >= 46 C.
#>
param(
    [string]$DeviceId = "",
    [string]$PackageName = "io.github.wanderssonalves.universal_emu",
    [int]$Cycles = 10,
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

$results = @()

for ($i = 1; $i -le $Cycles; $i++) {
    # Thermal safety check before each cycle
    $therm = (adb -s $DeviceId shell "dumpsys thermalservice" | Select-String "Thermal Status:\s*(\d+)" | Select-Object -First 1)
    $thermalStatus = if ($therm) { [int]$therm.Matches[0].Groups[1].Value } else { 0 }
    $battTempLine = (adb -s $DeviceId shell "dumpsys battery" | Select-String "temperature:\s*(\d+)" | Select-Object -First 1)
    $battTempC = if ($battTempLine) { [int]$battTempLine.Matches[0].Groups[1].Value / 10.0 } else { 0.0 }

    if ($thermalStatus -ge 3 -or $battTempC -ge 46.0) {
        Write-Warning "Benchmark interrompido por segurança térmica no ciclo $i (thermalStatus=$thermalStatus, batteryTempC=$battTempC)."
        break
    }

    $launchOut = adb -s $DeviceId shell am start -W -S -n "$PackageName/.MainActivity"
    $totalLine = $launchOut | Select-String "TotalTime:\s*(\d+)"
    $launchMs = if ($totalLine) { [int]$totalLine.Matches[0].Groups[1].Value } else { 0 }

    Start-Sleep -Milliseconds 1500
    $memOut = adb -s $DeviceId shell dumpsys meminfo $PackageName
    $pssLine = $memOut | Select-String "TOTAL PSS:\s*(\d+)"
    $rssLine = $memOut | Select-String "TOTAL RSS:\s*(\d+)"
    $nativeLine = $memOut | Select-String "Native Heap\s+(\d+)"
    $eglLine = $memOut | Select-String "EGL mtrack\s+(\d+)"

    $pssMb = if ($pssLine) { [math]::Round([int]$pssLine.Matches[0].Groups[1].Value / 1024.0, 2) } else { 0.0 }
    $rssMb = if ($rssLine) { [math]::Round([int]$rssLine.Matches[0].Groups[1].Value / 1024.0, 2) } else { 0.0 }
    $nativeMb = if ($nativeLine) { [math]::Round([int]$nativeLine.Matches[0].Groups[1].Value / 1024.0, 2) } else { 0.0 }
    $eglMb = if ($eglLine) { [math]::Round([int]$eglLine.Matches[0].Groups[1].Value / 1024.0, 2) } else { 0.0 }

    $results += [pscustomobject][ordered]@{
        cycle = $i
        launchMs = $launchMs
        totalPssMb = $pssMb
        totalRssMb = $rssMb
        nativeHeapMb = $nativeMb
        eglMtrackMb = $eglMb
        thermalStatus = $thermalStatus
        batteryTempC = $battTempC
    }

    Write-Host ("Ciclo {0}/{1}: launch={2}ms | PSS={3}MB | Native={4}MB | EGL={5}MB | Therm={6} ({7}C)" -f $i, $Cycles, $launchMs, $pssMb, $nativeMb, $eglMb, $thermalStatus, $battTempC)
    adb -s $DeviceId shell input keyevent KEYCODE_HOME | Out-Null
    Start-Sleep -Milliseconds 500
}

$summary = [ordered]@{
    timestampUtc = (Get-Date).ToUniversalTime().ToString("o")
    deviceId = $DeviceId
    packageName = $PackageName
    cyclesCompleted = $results.Count
    avgPssMb = if ($results.Count -gt 0) { [math]::Round(($results | Measure-Object -Property totalPssMb -Average).Average, 2) } else { 0 }
    maxPssMb = if ($results.Count -gt 0) { [math]::Round(($results | Measure-Object -Property totalPssMb -Maximum).Maximum, 2) } else { 0 }
    minPssMb = if ($results.Count -gt 0) { [math]::Round(($results | Measure-Object -Property totalPssMb -Minimum).Minimum, 2) } else { 0 }
    pssDeltaFirstToLastMb = if ($results.Count -ge 2) { [math]::Round($results[-1].totalPssMb - $results[0].totalPssMb, 2) } else { 0 }
    cycles = $results
}

if ($OutputJson) {
    $dir = Split-Path -Parent $OutputJson
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $summary | ConvertTo-Json -Depth 5 | Set-Content -Path $OutputJson -Encoding UTF8
}

Write-Host "`nResumo: avgPSS=$($summary.avgPssMb)MB | maxPSS=$($summary.maxPssMb)MB | delta(1->$($results.Count))=$($summary.pssDeltaFirstToLastMb)MB"
