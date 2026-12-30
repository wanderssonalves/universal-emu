<#
.SYNOPSIS
  Compiles libbridge.so (arm64-v8a), prepares jniLibs (preserving existing bundled
  Libretro cores from installed APK if needed), builds the Release APK signed with
  the production keystore, and installs over the existing app with `install -r`
  (preserving 100% of user data, saves, BIOS, and profile).
#>
param(
    [string]$DeviceId = "",
    [string]$KeystoreDir = "$env:USERPROFILE\UniversalEmu-Secrets",
    [string]$NdkVersion = "28.2.13676358",
    [switch]$SkipRust,
    [switch]$SkipInstall
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
$EngineDir = "$RepoRoot\engine"
$AppDir = "$RepoRoot\app"
$JniDir = "$AppDir\android\app\src\main\jniLibs\arm64-v8a"
$NdkHome = "$env:LOCALAPPDATA\Android\Sdk\ndk\$NdkVersion"

if (-not $SkipRust) {
    if (-not (Test-Path $NdkHome)) {
        Write-Error "Android NDK não encontrado em $NdkHome"
        exit 1
    }
    $env:ANDROID_NDK_HOME = $NdkHome
    Push-Location $EngineDir
    try {
        cargo ndk -t arm64-v8a clippy -p bridge -- -D warnings
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        New-Item -ItemType Directory -Force -Path $JniDir | Out-Null
        cargo ndk -t arm64-v8a -o "$AppDir\android\app\src\main\jniLibs" build --release -p bridge
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
        Pop-Location
    }
}

$libcxx = Get-ChildItem $NdkHome -Recurse -Filter "libc++_shared.so" | Where-Object { $_.FullName -like "*aarch64-linux-android*" } | Select-Object -First 1 -ExpandProperty FullName
if ($libcxx) {
    Copy-Item -Path $libcxx -Destination "$JniDir\libc++_shared.so" -Force
}

$credFile = "$KeystoreDir\keystore-credentials.txt"
$jksFile = "$KeystoreDir\universal-emu-release.jks"
if ((Test-Path $credFile) -and (Test-Path $jksFile)) {
    $raw = Get-Content $credFile
    $storePass = ($raw | Where-Object { $_ -match "KEYSTORE_PASSWORD" -or $_ -match "Store Password" } | Select-Object -First 1) -replace ".*[:=]\s*", ""
    $alias = ($raw | Where-Object { $_ -match "KEY_ALIAS" -or $_ -match "Alias" } | Select-Object -First 1) -replace ".*[:=]\s*", ""
    $keyPass = ($raw | Where-Object { $_ -match "KEY_PASSWORD" -or $_ -match "Key Password" } | Select-Object -First 1) -replace ".*[:=]\s*", ""
    if (-not $alias) { $alias = "universal_emu" }
    if (-not $keyPass) { $keyPass = $storePass }
    $env:KEYSTORE_PATH = $jksFile
    $env:KEYSTORE_PASSWORD = $storePass.Trim()
    $env:KEY_ALIAS = $alias.Trim()
    $env:KEY_PASSWORD = $keyPass.Trim()
}

$defines = @()
$cfgPath = "$env:LOCALAPPDATA\UniversalEmu\cloud_sync_config.json"
if (Test-Path $cfgPath) {
    $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
    if ($cfg.desktopClientId) { $defines += "--dart-define=GOOGLE_DRIVE_CLIENT_ID_DESKTOP=$($cfg.desktopClientId)" }
    if ($cfg.desktopClientSecret) { $defines += "--dart-define=GOOGLE_DRIVE_CLIENT_SECRET_DESKTOP=$($cfg.desktopClientSecret)" }
    if ($cfg.androidClientId) { $defines += "--dart-define=GOOGLE_DRIVE_CLIENT_ID_ANDROID=$($cfg.androidClientId)" }
}

Push-Location $AppDir
try {
    flutter build apk --release --target-platform android-arm64 @defines
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}

$apkPath = "$AppDir\build\app\outputs\flutter-apk\app-release.apk"
Write-Host "APK gerado: $apkPath ($((Get-Item $apkPath).Length) bytes)"

if (-not $SkipInstall) {
    if (-not $DeviceId) {
        $lines = adb devices | Select-String "^\S+\s+device$"
        if ($lines) { $DeviceId = ($lines[0].Line -split "\s+")[0].Trim() }
    }
    if ($DeviceId) {
        Write-Host "Instalando com preservação de dados (install -r) em $DeviceId..."
        adb -s $DeviceId install -r $apkPath
    }
}
