# Third-Party Notices

Universal_Emu incorporates or interacts with open-source software, libraries, APIs, and typefaces created by third parties. We gratefully acknowledge the authors and maintainers of the following projects.

---

## Emulation APIs & Cores

### Libretro / RetroArch API & Buildbot Cores
- **Project:** [Libretro](https://www.libretro.com/) / [RetroArch](https://github.com/libretro/RetroArch)
- **License:** MIT License (`libretro.h` API specification); individual Libretro cores obtained from the Libretro Buildbot or bundled for Android are distributed separately under their own respective licenses (including GPLv2, GPLv3, LGPL, MIT, and BSD).
- **Usage:** Universal_Emu implements a native Rust Libretro host (`engine/libretro_host`) compatible with the Libretro C ABI and manages compatible cores via `engine/core_manager`.

### rcheevos / RetroAchievements
- **Project:** [RetroAchievements / rcheevos](https://github.com/RetroAchievements/rcheevos)
- **License:** MIT License
- **Usage:** Provides ROM hashing, achievement runtime evaluation, memory-map inspection, and RetroAchievements API integration (`engine/retroachievements`).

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
