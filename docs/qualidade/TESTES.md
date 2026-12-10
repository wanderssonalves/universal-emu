# Relatório de Testes e Verificação — Universal Emu

**Data:** 2026-12-10  
**Auditor:** Role H (`h-qa-auditor`)  
**Escopo:** Verificação independente de todas as entregas (Wave 0, P0.1, P0.2, P0.3, Wave 2, Wave 3).

---

## 1. Resumo de Execuções (Baseline vs. Final)

| Suíte / Comando | Baseline (Wave 0) | Final (Pós-Integração) | Exit Code Final | Status |
|---|---|---|---|---|
| `cargo check --workspace` (`engine/`) | 0 erros, 0 warnings (`0.75s`) | 0 erros, 0 warnings (`0.17s`) | `0` | **PASS** |
| `cargo test --workspace` (`engine/`) | 7 passed, 0 failed, 4 ignored | **19 passed, 0 failed, 4 ignored** (`0.16s`) | `0` | **PASS** |
| `flutter analyze lib/core/bridge` (`app/`) | N/A | 0 issues (`0.5s`) | `0` | **PASS** |
| `flutter analyze lib test` (`app/`) | 38 `info` (0 errors, 0 warnings) | 39 `info` (0 errors, 0 warnings, `1.6s`) | `1`* | **PASS (0 erros/warnings)** |
| `flutter test` (`app/`) | 2 passed, 0 failed | **10 passed, 0 failed** (`~2s`) | `0` | **PASS** |
| Benchmark Release Switch + 20 ciclos GBA | N/A | 6/6 Switch PASS, 20/20 GBA PASS (`ANTES-DEPOIS.md`) | `0` | **PASS** |

> \* Nota sobre `flutter analyze lib test`: o código de saída `1` ocorre exclusivamente por 39 avisos de nível `info` (`deprecated_member_use` para `package:flutter/material.dart` introduzido no Flutter `3.50.2` após `v3.47.0-0.0.pre`, e `prefer_const_constructors` / `prefer_const_literals_to_create_immutables` pré-existentes). **Zero erros e zero warnings.**

---

## 2. Detalhamento dos Testes Rust (`cargo test --workspace`)

Executado em `C:\Users\wande\.gemini\antigravity\scratch\universal-emu\engine`:

- **`bridge` (4 passed, 0 failed):**
  - `tests::export_saves_zip_archives_nested_files` — `ok`
  - `tests::save_and_load_state_without_active_session_return_session_closed` — `ok`
  - `ffi::tests::ffi_catch_prevents_unwind` — `ok`
  - `ffi::tests::ffi_save_and_load_state_ex_handle_closed_session_and_null_path` — `ok`
- **`core_manager` (8 passed, 0 failed):**
  - `tests::sha256_matches_nist_vectors` — `ok`
  - `tests::catalogs_are_in_sync_and_contain_required_switch_and_aliases` — `ok`
  - `tests::rejects_tampered_zip_on_sha256_mismatch` — `ok`
  - `tests::rejects_path_traversal_absolute_paths_and_symlinks` — `ok`
  - `tests::skips_helper_dll_and_extracts_exact_core_dll_or_alias` — `ok`
  - `tests::rollback_preserves_previous_version_on_validation_failure` — `ok`
  - `bios::tests::validate_known_bios_accepts_variable_hash_firmware` — `ok`
  - `bios::tests::ps3_vita_wiiu_diagnostics_report_missing_and_present_correctly` — `ok`
- **`libretro_host` (7 passed, 0 failed, 4 ignored):**
  - `state_io::tests::atomic_write_creates_backup_and_recovers` — `ok`
  - `state_io::tests::rejects_empty_and_truncated_files` — `ok`
  - `session::tests::save_state_core_failure_returns_core_failed` — `ok`
  - `session::tests::save_state_unsupported_core_returns_unsupported` — `ok`
  - `session::tests::save_and_load_state_roundtrip_and_incompatible_rejection` — `ok`
  - `video::tests::converts_rgb565_with_pitch_padding` — `ok`
  - `video::tests::converts_xrgb8888` — `ok`
  - *Ignorados (requerem ROMs/driver WGL local):* `diag_all_cores_load`, `diag_citra_session`, `diag_melonds_session`, `core_profile_preserves_rendered_frame`.
- **`library` / `retroachievements`:** 0 unit tests (compilam limpos).

---

## 3. Detalhamento dos Testes Flutter (`flutter test`)

Executado em `C:\Users\wande\.gemini\antigravity\scratch\universal-emu\app`:

- `test/diagnostic_exporter_test.dart` (2 passed):
  - `DiagnosticExporter remove caminhos pessoais, nome de usuário, tokens e chaves` — `ok`
  - `DiagnosticExporter gera relatório sanitizado sem vazar username ou caminhos pessoais` — `ok`
- `test/library_persistence_test.dart` (3 passed):
  - `LibraryPersistence distingue primeira execução (null) e biblioteca vazia ([]) sem injetar jogos falsos` — `ok`
  - `LibraryPersistence preserva library.json corrompido como backup e retorna status corrupt` — `ok`
  - `CatalogExtensions deriva extensões do catálogo incluindo nro e nca para Nintendo Switch` — `ok`
- `test/player_save_state_test.dart` (3 passed):
  - `desabilita save/load state e explica save interno quando core não suporta serialização` — `ok`
  - `nunca exibe sucesso falso quando o motor retorna falha ao salvar` — `ok`
  - `exibe confirmação apenas após o motor confirmar SaveStateStatus.ok` — `ok`
- `test/widget_test.dart` (2 passed):
  - `tema aplica a paleta Console Archive e expõe AppTokens` — `ok`
  - `card focado usa anel de acento, não glow colorido difuso` — `ok`

---

## 4. Regressões Identificadas e Corrigidas Durante a Auditoria

1. **Warnings de depreciação em `libretro_host/src/session.rs`:** durante a verificação intermediária de `ab-saves-bridge`, `AtomicUsize::fetch_update` gerava 4 warnings no Rust 1.100.1; corrigido para `try_update` (0 warnings no build final).
2. **Falha transitória em `diagnostic_exporter_test.dart`:** durante o desenvolvimento de `ef-ui-player`, `authorization=Bearer abcdef123456` redigia apenas `Bearer` deixando o token visível; corrigido antes do fechamento, passando 10/10 em `flutter test`.
3. **Achados operacionais documentados para release:**
   - 4 arquivos intermediários de compilação (`adapter.obj`, `backend.obj`, `ue_switch_libretro.exp`, `ue_switch_libretro.lib`) presentes em `Desktop\Universal Emu\cores\`.
   - `app\build\windows\x64\runner\Release\bridge.dll` está desatualizado em relação ao `engine\target\release\bridge.dll` e precisará ser reconstruído/copiado no empacotamento final.
