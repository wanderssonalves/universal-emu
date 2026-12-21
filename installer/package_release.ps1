<#
.SYNOPSIS
    Assembles a clean portable Windows x64 Release folder and ZIP archive for Universal Emu.

.DESCRIPTION
    Packages:
      - Flutter Windows runner output (app/build/windows/x64/runner/Release)
      - Rust FFI engine (engine/target/release/bridge.dll)
      - Libretro cores & custom cores (cores/, including ue_switch/ and its private .NET 10 runtime)

    Strictly excludes ROMs, BIOS, firmware, decryption keys, user saves, save states,
    logs, and build intermediates (.obj, .exp, .lib, .pdb). Runs a post-staging
    verification check to guarantee none of those artifacts are present.

.EXAMPLE
    .\installer\package_release.ps1
    .\installer\package_release.ps1 -CoresDir "C:\Users\wande\Desktop\Universal Emu\cores"
    .\installer\package_release.ps1 -SkipZip -BuildInstaller
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = "",
    [string]$Version = "",
    [string]$FlutterReleaseDir = "",
    [string]$BridgeDllPath = "",
    [string]$CoresDir = "",
    [string]$OutputDir = "",
    [switch]$SkipZip,
    [switch]$SkipCores,
    [switch]$BuildInstaller
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Directories that must NEVER be copied from cores/
$ExcludedDirNames = @(
    "roms", "rom", "games", "bios", "firmware", "keys",
    "saves", "save", "savestates", "states",
    "bis", "nand", "sdmc", "logs", "cache",
    "shaders", "shader_cache", "screenshots", "cheats",
    "temp", "tmp"
)

# Specific filenames that must NEVER be packaged
$ExcludedFileNames = @(
    "prod.keys", "title.keys", "key_retail.bin", "aes_keys.txt",
    "ue_switch_config.json", "settings.json", "config.json"
)

# Extensions that must NEVER be copied from cores/
$ExcludedCoreExtensions = @(
    # Keys & firmware
    ".keys", ".key", ".pup", ".rom", ".bios", ".fw",
    # ROMs & disc images
    ".nes", ".sfc", ".smc", ".gb", ".gbc", ".gba", ".nds", ".3ds", ".cia",
    ".nsp", ".xci", ".nsz", ".xcz", ".nro", ".nso",
    ".iso", ".cso", ".chd", ".pbp", ".rvz", ".wbfs", ".wad", ".vpk",
    ".rpx", ".wud", ".wux", ".pkg", ".bin", ".cue", ".img", ".mdf", ".mds",
    ".z64", ".n64", ".v64", ".md", ".gen", ".sms", ".gg", ".pce",
    ".ngp", ".ngc", ".ws", ".wsc", ".a26", ".a78", ".lnx",
    ".zip", ".7z", ".rar",
    # Saves & save states
    ".srm", ".sav", ".state", ".state0", ".state1", ".state2", ".state3", ".state4",
    ".state5", ".state6", ".state7", ".state8", ".state9", ".oops",
    ".mcr", ".mcd", ".gci", ".dsv", ".eep", ".fla", ".sra", ".nv",
    # Build intermediates & logs
    ".obj", ".exp", ".lib", ".pdb", ".log"
)

function Get-PubspecVersion {
    param([string]$PubspecPath)
    if (Test-Path -LiteralPath $PubspecPath) {
        $match = Select-String -Path $PubspecPath -Pattern '^\s*version:\s*["'']?([0-9]+\.[0-9]+\.[0-9]+)(?:\+[0-9]+)?["'']?' | Select-Object -First 1
        if ($match) {
            return $match.Matches[0].Groups[1].Value
        }
        Write-Warning "Could not parse 'version: X.Y.Z+N' from '$PubspecPath'; falling back to 1.0.0."
    }
    else {
        Write-Warning "pubspec.yaml not found at '$PubspecPath'; falling back to 1.0.0."
    }
    return "1.0.0"
}

function Copy-FilteredTree {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDir,
        [Parameter(Mandatory = $true)][string]$DestDir,
        [string[]]$ExcludeDirs = @(),
        [string[]]$ExcludeFiles = @(),
        [string[]]$ExcludeExts = @()
    )

    if (-not (Test-Path $DestDir)) {
        New-Item -ItemType Directory -Path $DestDir -Force | Out-Null
    }

    $entries = Get-ChildItem -LiteralPath $SourceDir -Force
    foreach ($entry in $entries) {
        $nameLower = $entry.Name.ToLowerInvariant()
        if ($entry.PSIsContainer) {
            if ($ExcludeDirs -contains $nameLower) {
                Write-Verbose "Skipping excluded directory: $($entry.FullName)"
                continue
            }
            $nextDest = Join-Path $DestDir $entry.Name
            Copy-FilteredTree -SourceDir $entry.FullName -DestDir $nextDest `
                -ExcludeDirs $ExcludeDirs -ExcludeFiles $ExcludeFiles -ExcludeExts $ExcludeExts
        }
        else {
            if ($ExcludeFiles -contains $nameLower) {
                Write-Verbose "Skipping excluded file: $($entry.FullName)"
                continue
            }
            $extLower = $entry.Extension.ToLowerInvariant()
            if ($extLower -and ($ExcludeExts -contains $extLower)) {
                Write-Verbose "Skipping excluded extension ($extLower): $($entry.FullName)"
                continue
            }
            Copy-Item -LiteralPath $entry.FullName -Destination (Join-Path $DestDir $entry.Name) -Force
        }
    }
}

function Assert-CleanStaging {
    param([Parameter(Mandatory = $true)][string]$StagingDir)

    $forbiddenDirs = Get-ChildItem -LiteralPath $StagingDir -Directory -Recurse -Force | Where-Object {
        $ExcludedDirNames -contains $_.Name.ToLowerInvariant()
    }
    if ($forbiddenDirs) {
        $paths = ($forbiddenDirs | ForEach-Object { $_.FullName }) -join ", "
        throw "Forbidden user/data directories detected in staging output: $paths"
    }

    # Check files (skip Flutter's data/ directory for .bin like AssetManifest.bin)
    $flutterDataDir = (Join-Path $StagingDir "data").ToLowerInvariant()
    $forbiddenFiles = Get-ChildItem -LiteralPath $StagingDir -File -Recurse -Force | Where-Object {
        $fullLower = $_.FullName.ToLowerInvariant()
        if ($fullLower.StartsWith($flutterDataDir + [System.IO.Path]::DirectorySeparatorChar)) {
            return $false
        }
        $nameLower = $_.Name.ToLowerInvariant()
        $extLower = $_.Extension.ToLowerInvariant()
        ($ExcludedFileNames -contains $nameLower) -or ($extLower -and ($ExcludedCoreExtensions -contains $extLower))
    }
    if ($forbiddenFiles) {
        $paths = ($forbiddenFiles | ForEach-Object { $_.FullName }) -join ", "
        throw "Forbidden ROM/BIOS/firmware/key/save/intermediate files detected in staging output: $paths"
    }
}

function Find-IsccExe {
    $cmd = Get-Command "ISCC.exe" -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    $candidates = @(
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate)) {
            return $candidate
        }
    }
    return $null
}

# Resolve defaults
if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = Split-Path -Parent $PSScriptRoot
}
if ([string]::IsNullOrWhiteSpace($Version)) {
    $Version = Get-PubspecVersion -PubspecPath (Join-Path $RepoRoot "app\pubspec.yaml")
}
if ([string]::IsNullOrWhiteSpace($FlutterReleaseDir)) {
    $FlutterReleaseDir = Join-Path $RepoRoot "app\build\windows\x64\runner\Release"
}
if ([string]::IsNullOrWhiteSpace($BridgeDllPath)) {
    $BridgeDllPath = Join-Path $RepoRoot "engine\target\release\bridge.dll"
}
if ([string]::IsNullOrWhiteSpace($CoresDir)) {
    $repoCores = Join-Path $RepoRoot "cores"
    $desktopCores = Join-Path $env:USERPROFILE "Desktop\Universal Emu\cores"
    if (Test-Path $repoCores) {
        $CoresDir = $repoCores
    }
    elseif (Test-Path $desktopCores) {
        Write-Warning "Repo cores/ not found; falling back to $desktopCores"
        $CoresDir = $desktopCores
    }
    else {
        $CoresDir = $repoCores
    }
}
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = Join-Path $RepoRoot "installer\dist"
}

$PackageName = "UniversalEmu-v$Version-win-x64-portable"
$StagingDir = Join-Path $OutputDir $PackageName
$ZipPath = Join-Path $OutputDir "$PackageName.zip"

Write-Host "=== Universal Emu Release Packager (v$Version) ===" -ForegroundColor Cyan
Write-Host "RepoRoot          : $RepoRoot"
Write-Host "FlutterReleaseDir : $FlutterReleaseDir"
Write-Host "BridgeDllPath     : $BridgeDllPath"
Write-Host "CoresDir          : $CoresDir"
Write-Host "StagingDir        : $StagingDir"

# Validate required build artifacts
if (-not (Test-Path (Join-Path $FlutterReleaseDir "universal_emu.exe"))) {
    throw "Missing Flutter release executable at '$FlutterReleaseDir\universal_emu.exe'. Run 'flutter build windows --release' first."
}
if (-not (Test-Path (Join-Path $FlutterReleaseDir "flutter_windows.dll"))) {
    throw "Missing 'flutter_windows.dll' in '$FlutterReleaseDir'."
}
if (-not (Test-Path $BridgeDllPath)) {
    throw "Missing Rust engine DLL at '$BridgeDllPath'. Run 'cargo build --release -p bridge' in engine/ first."
}
if (-not $SkipCores -and -not (Test-Path $CoresDir)) {
    throw "Missing cores directory at '$CoresDir'. Pass -CoresDir <path> or -SkipCores."
}

# Clean previous staging folder & zip
if (Test-Path $StagingDir) {
    Remove-Item -LiteralPath $StagingDir -Recurse -Force
}
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

# 1. Copy Flutter Release output (excluding any stray .pdb/.log)
Write-Host "[1/4] Copying Flutter Windows Release..." -ForegroundColor Yellow
Copy-FilteredTree -SourceDir $FlutterReleaseDir -DestDir $StagingDir `
    -ExcludeDirs $ExcludedDirNames -ExcludeFiles $ExcludedFileNames -ExcludeExts @(".pdb", ".log", ".obj", ".exp", ".lib")

# 2. Copy Rust bridge.dll (ensuring the latest engine/target/release/bridge.dll is used)
Write-Host "[2/4] Copying engine bridge.dll..." -ForegroundColor Yellow
Copy-Item -LiteralPath $BridgeDllPath -Destination (Join-Path $StagingDir "bridge.dll") -Force

# 3. Copy cores/ (including ue_switch/ + private .NET 10 runtime) with strict exclusions
if (-not $SkipCores) {
    Write-Host "[3/4] Copying cores/ (excluding ROMs, BIOS, firmware, keys, saves, logs)..." -ForegroundColor Yellow
    $destCores = Join-Path $StagingDir "cores"
    Copy-FilteredTree -SourceDir $CoresDir -DestDir $destCores `
        -ExcludeDirs $ExcludedDirNames -ExcludeFiles $ExcludedFileNames -ExcludeExts $ExcludedCoreExtensions

    $ueSwitchDir = Join-Path $destCores "ue_switch"
    $ueSwitchDotnet = Join-Path $ueSwitchDir "dotnet"
    if ((Test-Path $ueSwitchDir) -and -not (Test-Path $ueSwitchDotnet)) {
        Write-Warning "ue_switch/ was found without a private 'dotnet/' runtime folder."
    }
}
else {
    Write-Host "[3/4] Skipping cores/ (-SkipCores specified)." -ForegroundColor DarkGray
}

# 4. Verify staged output is clean
Write-Host "[4/4] Verifying staged release has no ROMs, BIOS, firmware, keys, or saves..." -ForegroundColor Yellow
Assert-CleanStaging -StagingDir $StagingDir

$fileCount = (Get-ChildItem -LiteralPath $StagingDir -File -Recurse).Count
$totalMb = [math]::Round(((Get-ChildItem -LiteralPath $StagingDir -File -Recurse | Measure-Object -Property Length -Sum).Sum / 1MB), 2)
Write-Host "Staged $fileCount files ($totalMb MB) into $StagingDir" -ForegroundColor Green

if (-not $SkipZip) {
    if (Test-Path $ZipPath) {
        Remove-Item -LiteralPath $ZipPath -Force
    }
    Write-Host "Creating portable ZIP archive: $ZipPath" -ForegroundColor Yellow
    Compress-Archive -Path (Join-Path $StagingDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal
    $zipMb = [math]::Round(((Get-Item -LiteralPath $ZipPath).Length / 1MB), 2)
    Write-Host "Created ZIP ($zipMb MB): $ZipPath" -ForegroundColor Green
}

if ($BuildInstaller) {
    $iscc = Find-IsccExe
    if (-not $iscc) {
        throw "Inno Setup compiler (ISCC.exe) not found. Install Inno Setup 6 and retry."
    }
    $issPath = Join-Path $PSScriptRoot "universal_emu.iss"
    Write-Host "Running Inno Setup compiler: $iscc" -ForegroundColor Yellow
    & $iscc "/DMyAppVersion=$Version" "/DSourceDir=$StagingDir" "/DMyOutputDir=$OutputDir" $issPath
    if ($LASTEXITCODE -ne 0) {
        throw "ISCC.exe failed with exit code $LASTEXITCODE"
    }
}

Write-Host "Done." -ForegroundColor Cyan
