$ErrorActionPreference = "Continue"

$sdkRoot = "$env:LOCALAPPDATA\Android\Sdk"
$jdk = Get-ChildItem "C:\Program Files\Microsoft\jdk-17*" -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
$flutterBin = "C:\Users\wande\flutter\bin"
$appDir = "C:\Users\wande\.gemini\antigravity\scratch\universal-emu\app"

$env:ANDROID_HOME = $sdkRoot
$env:ANDROID_SDK_ROOT = $sdkRoot
if ($jdk) {
    $env:JAVA_HOME = $jdk.FullName
    $env:PATH = "$($jdk.FullName)\bin;$env:PATH"
}
$env:PATH = "$sdkRoot\platform-tools;$sdkRoot\emulator;$flutterBin;$env:PATH"

$adb = "$sdkRoot\platform-tools\adb.exe"
$emulator = "$sdkRoot\emulator\emulator.exe"

Write-Host "=== Universal Emu Mobile - Launcher de Teste ===" -ForegroundColor Cyan

# Verifica se ja existe um dispositivo/emulador Android conectado
$devicesOutput = & $adb devices 2>&1 | Out-String
$emulatorId = ($devicesOutput -split "`r?`n" | Where-Object { $_ -match "^(emulator-\d+)\s+device" } | ForEach-Object { $Matches[1] } | Select-Object -First 1)

if (-not $emulatorId) {
    Write-Host "[1/3] Iniciando emulador Android (UniversalEmu_Pixel)..." -ForegroundColor Yellow
    Start-Process -FilePath $emulator -ArgumentList "-avd", "UniversalEmu_Pixel", "-no-snapshot-load", "-no-metrics" -WindowStyle Hidden
    Write-Host "[2/3] Aguardando o Android terminar de ligar..." -ForegroundColor Yellow

    $booted = $false
    for ($i = 0; $i -lt 90; $i++) {
        $devicesOutput = & $adb devices 2>&1 | Out-String
        $emulatorId = ($devicesOutput -split "`r?`n" | Where-Object { $_ -match "^(emulator-\d+)\s+device" } | ForEach-Object { $Matches[1] } | Select-Object -First 1)
        if ($emulatorId) {
            $prop = (& $adb -s $emulatorId shell getprop sys.boot_completed 2>$null | Out-String).Trim()
            if ($prop -eq "1") {
                $booted = $true
                break
            }
        }
        Start-Sleep -Seconds 2
    }

    if (-not $booted) {
        Write-Host "Aviso: O emulador demorou para responder, tentando iniciar mesmo assim..." -ForegroundColor DarkYellow
    }
} else {
    Write-Host "[1/3] Emulador Android ja ativo: $emulatorId" -ForegroundColor Green
}

Set-Location $appDir

# Copia ROMs de teste para a pasta Download do emulador se ainda nao existirem
if ($emulatorId) {
    $hasRom = (& $adb -s $emulatorId shell "ls /sdcard/Download/Pokemon_Emerald_PTBR.gba 2>/dev/null" | Out-String).Trim()
    if (-not $hasRom) {
        $rom1 = "C:\Users\wande\Downloads\Pokemon_Emulacao\02_Jogos\01_GBA\PK EMR (PT-BR).gba"
        if (Test-Path $rom1) {
            Write-Host "[+] Copiando Pokemon Emerald (PT-BR) para /sdcard/Download/ do emulador..." -ForegroundColor Cyan
            & $adb -s $emulatorId push "$rom1" "/sdcard/Download/Pokemon_Emerald_PTBR.gba" | Out-Null
        }
    }
}

Write-Host "[3/3] Executando Universal Emu no Android (pressione 'r' para Hot Reload, 'q' para sair)..." -ForegroundColor Green

if ($emulatorId) {
    flutter run -d $emulatorId
} else {
    flutter run
}

Write-Host ""
Read-Host "Pressione Enter para fechar"
