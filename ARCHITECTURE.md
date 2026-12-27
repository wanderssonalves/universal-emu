# Universal Emu — Architecture Reference

Universal Emu is a cross-platform (Windows Desktop & Android Mobile) multi-system emulator built with a **Rust native engine** (`engine/`) and a **Flutter UI** (`app/`).

## 1. Rust Workspace (`engine/`)

The Cargo workspace cleanly isolates libretro hosting, FFI bindings, core/BIOS management, library indexing, achievements, and automated QA:

- **`engine/libretro_host/`** — Libretro C-ABI host, dynamic core loader, audio ring buffer, gamepad backends (`hid_pad.rs`, `winmm_pad.rs`), and modularized runtime subsystems:
  - `src/callbacks/` — `mod.rs`, `env_cb.rs`, `video_audio_cb.rs`, `input_cb.rs`, `core_options.rs`, `core_defaults.rs`, `tests.rs`
  - `src/hw_render/` — `mod.rs`, `egl_offscreen.rs`, `egl_ffi.rs`, `egl_tests.rs`, `win_wgl.rs`
  - `src/session/` — `mod.rs`, `worker_loop.rs`, `rom_prep.rs`, `tests.rs`
- **`engine/bridge/`** — Native C-ABI + Android JNI surface consumed by Flutter (`cdylib`/`staticlib`):
  - `src/ffi/` — `mod.rs`, `emulation.rs`, `cores_bios.rs`, `saves_secrets_ra.rs`, `android_jni.rs`
- **`engine/core_manager/`** — Core catalog download/extraction, platform binary routing, and BIOS validation (`bios.rs`).
- **`engine/library/`** — ROM scanning, No-Intro/Redump hashing, multi-disc grouping, and metadata indexing.
- **`engine/retroachievements/`** — RetroAchievements authentication, game hashing, and runtime unlock tracking.
- **`engine/qa_runner/`** — Headless libretro integration tests and frame/audio verification harness.
- **`engine/custom_cores/`** — Custom core scaffolding (`common`, `ue_ps3_core`, `ue_vita_core`, `ue_wiiu_core`).

## 2. Flutter Layered Architecture (`app/lib/`)

`app/lib/` enforces a strict **unidirectional dependency rule**:

```text
app/lib/features/*  ──▶  app/lib/core/*
app/lib/core/*      ──✗  app/lib/features/*  (FORBIDDEN)
```

- **`app/lib/core/`** — Pure domain models, services, controllers, native FFI wrappers, and shared primitives:
  - `bios/`, `bridge/`, `catalog/`, `cloud/`, `controllers/`, `input/`, `l10n/`, `library/`, `models/`, `profile/`, `rom/`, `settings/`, `theme/`, `update/`, `widgets/`
- **`app/lib/features/`** — Screen-level UI, feature workflows, and modular sub-widgets:
  - `cores/`, `home/`, `library/`, `onboarding/`, `player/`, `profile/`, `settings/`
- **`app/lib/l10n/`** — Generated localization files (excluded from manual line-count guardrails).

## 3. Test Layout (`app/test/`)

Tests mirror the application layering and include automated architecture enforcement:

- `app/test/core/` — Unit tests for core domain logic, settings, BIOS routing, cloud sync, catalog parsing, input bindings, profile, and ROM import.
- `app/test/features/` — Widget and integration tests for screens, player session/HUD/viewport/touch controls, library persistence, cores, onboarding, and settings.
- `app/test/fakes/` — Shared test doubles (e.g., `fake_native_bridge.dart`).
- `app/test/architecture_test.dart` — Executable architectural guardrails run on every `flutter test`.

## 4. Automated CI Guardrails

Every push to `main` is verified locally and in GitHub Actions (`Windows release` and `Android APK release`):

| Guardrail | Scope | Limit / Rule |
| --- | --- | --- |
| Layer boundary | `app/lib/core/**/*.dart` | **0** `import`/`export` directives referencing `features/` |
| Dart file size | `app/lib/**/*.dart` (excl. `l10n/`) | **<= 950 lines** per file |
| Rust file size | `engine/**/*.rs` (excl. `target/`, `third_party/`) | **<= 1,100 lines** per file |
| Rust quality | `engine/` workspace + `aarch64-linux-android` | `cargo test --workspace --locked` & `cargo clippy ... -D warnings` |
| Flutter quality | `app/` | `flutter analyze --no-fatal-infos lib test` & `flutter test` |
