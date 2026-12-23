# Third-Party Notices

Universal_Emu is an open-source emulation frontend and hub (MIT License) built on top of the **Libretro API** and community-developed emulators. Universal_Emu does **not** include, bundle, or distribute ROMs, copyrighted game assets, or proprietary BIOS/firmware files.

We gratefully acknowledge and credit all upstream authors and maintainers of the following projects.

---

## Emulation APIs

### Libretro / RetroArch API & Buildbot Cores
- **Project:** [Libretro](https://www.libretro.com/) / [RetroArch](https://github.com/libretro/RetroArch)
- **License:** MIT License (`libretro.h` API specification)
- **Usage:** Universal_Emu implements a native Rust Libretro host (`engine/libretro_host`) compatible with the Libretro C ABI and manages compatible cores via `engine/core_manager`.

### rcheevos / RetroAchievements
- **Project:** [RetroAchievements / rcheevos](https://github.com/RetroAchievements/rcheevos)
- **License:** MIT License
- **Usage:** Provides ROM hashing, achievement runtime evaluation, memory-map inspection, and RetroAchievements API integration (`engine/retroachievements`).

---

## Emulation Cores & Third-Party Emulators

> **Android APK `.so` Bundling & GPL Source Offer:** To comply with Android 10+ W^X (`noexec` data directory) restrictions, precompiled `arm64-v8a` Libretro `.so` binaries from the official Libretro Buildbot are packaged inside `jniLibs/arm64-v8a/` of the Android APK. Every core remains unmodified and licensed under its own original license listed below. Complete corresponding source code for every GPL/LGPL/MPL core is publicly available at its official upstream repository below (and via the Libretro Buildbot source repositories).
>
> **Non-Commercial Clause Notice (`Snes9x`, `Genesis Plus GX`, `PicoDrive`):** `Snes9x` (as well as `Genesis Plus GX` and `PicoDrive`) is licensed strictly for **non-commercial use**. Universal_Emu is distributed **free of charge and strictly for non-commercial purposes**.

| Emulator / Core | System(s) | Distribution | License | Official Source Repository |
| :--- | :--- | :--- | :--- | :--- |
| **FCEUmm** | NES / Famicom | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/libretro-fceumm |
| **Snes9x** | Super Nintendo (SNES) | Libretro Core (PC & APK) | Non-Commercial | https://github.com/libretro/snes9x |
| **Gambatte** | Game Boy / Game Boy Color | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/gambatte-libretro |
| **mGBA** | Game Boy Advance | Libretro Core (PC & APK) | MPL-2.0 | https://github.com/mgba-emu/mgba |
| **Mupen64Plus-Next** | Nintendo 64 | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/mupen64plus-libretro-nx |
| **melonDS** | Nintendo DS | Libretro Core (PC & APK) | GPLv3 | https://github.com/libretro/melonDS |
| **Citra / Azahar** | Nintendo 3DS | Libretro Core (PC & APK) | GPLv2 | https://github.com/azahar-emu/azahar |
| **Dolphin** | GameCube / Wii | Libretro Core (PC & APK) | GPLv2+ | https://github.com/libretro/dolphin |
| **Genesis Plus GX** | Mega Drive / Master System / Game Gear / Sega CD | Libretro Core (PC & APK) | Non-Commercial | https://github.com/libretro/Genesis-Plus-GX |
| **PicoDrive** | Sega 32X / Mega Drive | Libretro Core (PC & APK) | MAME / Non-Commercial | https://github.com/libretro/picodrive |
| **Beetle Saturn** | Sega Saturn | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/beetle-saturn-libretro |
| **Flycast** | Sega Dreamcast | Libretro Core (PC & APK) | GPLv2 | https://github.com/flyinghead/flycast |
| **PCSX-ReARMed** | PlayStation 1 | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/pcsx_rearmed |
| **LRPS2 / PCSX2** | PlayStation 2 (Desktop) | Libretro Core (PC) | GPLv3 | https://github.com/libretro/LRPS2 |
| **Play!** | PlayStation 2 (Android) | Libretro Core (APK) | BSD-2-Clause | https://github.com/jpd002/Play- |
| **PPSSPP** | PlayStation Portable (PSP) | Libretro Core (PC & APK) | GPLv2+ | https://github.com/hrydgard/ppsspp |
| **Stella** | Atari 2600 | Libretro Core (PC & APK) | GPLv2 | https://github.com/stella-emu/stella |
| **ProSystem** | Atari 7800 | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/prosystem-libretro |
| **Beetle NeoPop** | Neo Geo Pocket / Color | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/beetle-ngp-libretro |
| **Beetle VB** | Virtual Boy | Libretro Core (PC & APK) | GPLv2 | https://github.com/libretro/beetle-vb-libretro |
| **RPCS3** | PlayStation 3 (Desktop) | External Launcher (not bundled) | GPLv2 | https://github.com/RPCS3/rpcs3 |
| **Vita3K** | PlayStation Vita (Desktop & Android) | Libretro Core / External App Launcher (not bundled) | GPLv2 | https://github.com/Vita3K/Vita3K |
| **Cemu** | Wii U (Desktop & Android) | Libretro Core / External App Launcher (not bundled) | MPL-2.0 | https://github.com/cemu-project/Cemu |
| **Ryujinx** | Nintendo Switch (Desktop) | External Launcher (not bundled) | MIT | https://ryujinx.app/ |
| **Eden** | Nintendo Switch (Android) | External App Launcher (not bundled) | GPLv3+ | https://github.com/eden-emulator/Releases |
| **Citron** | Nintendo Switch (Android) | External App Launcher (not bundled) | GPLv3+ | https://git.citron-emu.org/Citron/Citron |
| **Kenji-NX** | Nintendo Switch (Android) | External App Launcher (not bundled) | MIT | https://github.com/Kenji-NX/Android-Releases |
| **RPCSX** | PlayStation 3 (Android) | External App Launcher (not bundled) | GPLv2 | https://github.com/RPCSX/rpcsx-ui-android |
| **aPS3e** | PlayStation 3 (Android) | External App Launcher (not bundled) | GPLv2 | https://github.com/aenu1/aps3e |
| **NetherSX2 / AetherSX2** | PlayStation 2 (Android, Optional) | External App Launcher (not bundled) | LGPLv3 / Community Patch | https://github.com/Trixarian/NetherSX2-patch |

---

## Application Frameworks & SDKs

### Flutter & Dart SDK
- **Project:** [Flutter](https://flutter.dev/) & [Dart](https://dart.dev/) (Google LLC and contributors)
- **License:** BSD 3-Clause License
- **Usage:** Powers the cross-platform Console Archive UI for Windows x64 and Android arm64-v8a (`app/`).

---

## Rust Crates

Universal_Emu's native engine (`engine/`) relies on open-source crates from [crates.io](https://crates.io/), including:

| Crate | Purpose | License |
| :--- | :--- | :--- |
| [`cpal`](https://crates.io/crates/cpal) | Cross-platform low-latency audio output | Apache-2.0 |
| [`rusqlite`](https://crates.io/crates/rusqlite) | Embedded SQLite bindings for local metadata & persistence | MIT |
| [`reqwest`](https://crates.io/crates/reqwest) | HTTP client (`rustls-tls`) for core downloads, artwork & RetroAchievements | MIT OR Apache-2.0 |
| [`libloading`](https://crates.io/crates/libloading) | Safe dynamic library loading (`.dll` / `.so`) for Libretro cores | ISC |
| [`zip`](https://crates.io/crates/zip) | Archive extraction and save backup/restore handling | MIT |
| [`serde`](https://crates.io/crates/serde) | Serialization and deserialization framework (`serde`, `serde_json`) | MIT OR Apache-2.0 |

> Full transitive dependency trees and exact crate/package versions are recorded in `engine/Cargo.lock` and `app/pubspec.lock`.

---

## Typography & Fonts

All bundled UI and monospace fonts are licensed under the **SIL Open Font License 1.1 (OFL-1.1)**:

- **Inter** — Rasmus Andersson ([rsms/inter](https://github.com/rsms/inter)) — SIL OFL 1.1
- **Space Grotesk** — Florian Karsten ([floriankarsten/space-grotesk](https://github.com/floriankarsten/space-grotesk)) — SIL OFL 1.1
- **JetBrains Mono** — JetBrains s.r.o. ([JetBrains/JetBrainsMono](https://github.com/JetBrains/JetBrainsMono)) — SIL OFL 1.1
