# Universal Emu — Windows Packaging & Installer

This directory contains the scripts to assemble a clean **portable Windows x64 release** (folder + `.zip`) and a **Windows installer** (`.exe` via Inno Setup 6).

## Prerequisites

1. **Rust Engine (`bridge.dll`)**:
   ```powershell
   cd engine
   cargo build --release -p bridge
   ```
   Expected output: `engine/target/release/bridge.dll`

2. **Flutter Windows App (`universal_emu.exe`)**:
   ```powershell
   cd app
   flutter build windows --release
   ```
   Expected output: `app/build/windows/x64/runner/Release/`

3. **Cores (`cores/`)**:
   Place libretro core DLLs and `ue_switch/` (including `ue_switch_libretro.dll` and its private `dotnet/` .NET 10 runtime) in `<repo>/cores/` (or pass `-CoresDir <path>` to `package_release.ps1`).

4. **Inno Setup 6** *(optional, only required for `.exe` installer)*:
   Install [Inno Setup 6](https://jrsoftware.org/isinfo.php) so `ISCC.exe` is available.

---

## 1. Build Portable Release Folder & ZIP

Run from the repository root:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\package_release.ps1
```

Useful options:
- `-CoresDir "C:\path\to\cores"`: Override the cores source directory (if `<repo>\cores` does not exist, the script checks `%USERPROFILE%\Desktop\Universal Emu\cores` as a fallback).
- `-Version "0.1.0"`: Override the version (defaults to the version in `app/pubspec.yaml`).
- `-OutputDir "C:\path\to\dist"`: Override the output directory (defaults to `installer\dist`).
- `-SkipZip`: Stage the portable folder only, without compressing a `.zip`.
- `-SkipCores`: Stage only the Flutter app and `bridge.dll` without `cores/`.
- `-BuildInstaller`: Automatically invoke `ISCC.exe` after staging.

Outputs in `installer/dist/`:
- `UniversalEmu-v<version>-win-x64-portable/` (portable folder)
- `UniversalEmu-v<version>-win-x64-portable.zip` (portable ZIP archive)

---

## 2. Build Windows Installer (`.exe`)

After staging the portable folder (e.g. with `-SkipZip` or a full run):

```powershell
& "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" .\installer\universal_emu.iss
```

Or combine both steps in one command:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\package_release.ps1 -SkipZip -BuildInstaller
```

Output in `installer/dist/`:
- `UniversalEmu-v<version>-win-x64-setup.exe`

You can also override variables on the `ISCC.exe` command line:
```powershell
& "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" /DMyAppVersion=0.1.0 /DSourceDir="dist\UniversalEmu-v0.1.0-win-x64-portable" .\installer\universal_emu.iss
```

---

## Safety & Exclusions

`package_release.ps1` and `universal_emu.iss` **never** package user or copyrighted content:
- **Excluded directories**: `roms`, `rom`, `games`, `bios`, `firmware`, `keys`, `saves`, `save`, `savestates`, `states`, `bis`, `nand`, `sdmc`, `logs`, `cache`, `shaders`, `shader_cache`, `screenshots`, `cheats`, `temp`, `tmp`
- **Excluded files/extensions**: decryption keys (`*.keys`, `*.key`, `prod.keys`, `title.keys`), ROM/disc images (`.nsp`, `.xci`, `.nsz`, `.xcz`, `.nes`, `.sfc`, `.gba`, `.iso`, `.chd`, etc.), BIOS/firmware (`.pup`, `.rom`, `.bios`, `.fw`), save files/states (`.srm`, `.sav`, `.state*`), user configs (`ue_switch_config.json`, `settings.json`), and build intermediates (`.obj`, `.exp`, `.lib`, `.pdb`, `.log`).

After copying, `package_release.ps1` runs `Assert-CleanStaging` to verify that zero forbidden directories or files exist in the staged release.
