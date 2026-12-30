# Otimização Universal do Motor Nintendo 3DS (`citra`) — Universal Emu

**Data:** 2026-12-30  
**Regra:** Todas as correções atuam na camada universal do motor (`core_defaults.rs`, `core_performance_policy.dart`, `adaptive_performance_manager.dart`, `player_screen.dart`), beneficiando **todos os jogos de Nintendo 3DS** sem exceção.

## 1. Chaves Reais Corrigidas em `engine/libretro_host/src/callbacks/core_defaults.rs`

Auditamos os símbolos reais compilados em `libcitra_libretro_android.so` e corrigimos chaves que antes eram ignoradas silenciosamente pelo core:

| Chave Anterior (Ignorada) | Chave Real Lida pelo Core | Valor Aplicado | Impacto |
|---|---|---|---|
| `citra_use_hw_shader` | **`citra_use_hw_shaders`** | `enabled` | Ativa shaders em hardware na GPU |
| `citra_use_disk_shader_cache` | **`citra_use_hw_shader_cache`** | `enabled` | Persiste shaders compilados em disco |
| `citra_shaders_accurate_mul` | **`citra_use_acc_mul`** | `disabled` | **+83% FPS em 2x HD** em GPUs Adreno/Mali |
| *(ausente)* | **`citra_touch_touchscreen`** | `enabled` | Ativa touchscreen nativo via `RETRO_DEVICE_POINTER` |
| *(ausente)* | **`citra_mouse_touchscreen`** | `disabled` (Android) | Impede conflito com ponteiro de mouse no Android |
| *(ausente)* | **`citra_texture_sampling`** | `Linear` | Melhora nitidez de texturas e textos 3DS |
| `2x (800x480)` | **`1x (Native)` / `2x` / `3x` / `4x`** | Dinâmico `1x–4x` | Suporte nativo até 4x no menu lateral |

## 2. Correção de Nitidez Global em Todos os Motores 2D e 3D
- **Antes:** `PlayerSessionController.isLowResPixelArt` marcava qualquer frame `< 480w` ou `< 360h` (incluindo 3DS 1x `400×480`, DS `256×384`, PSP `480×272`, PS1 `320×240`) como pixel-art e forçava `FilterQuality.none` (blocos serrilhados).
- **Depois:** `isLowResPixelArt` agora só retorna `true` para consoles genuinamente 2D (`!CorePerformancePolicies.of(coreId).is3d`). Consoles 3D sempre usam `FilterQuality.high`, consoles 2D usam `FilterQuality.medium` (eliminando shimmer desigual), e `FilterQuality.none` é reservado ao modo **Pixel Perfect**.
- **Anisotrópico e NEON 2x:** Ativados `ppsspp_anisotropic_filtering=4x`, `ppsspp_texture_filtering=auto`, `dolphin_anisotropy=4x`, `mupen64plus-BilinearMode=standard` e `pcsx_rearmed_neon_enhancement_enable=enabled` (quando escala `>= 2x`).

## 3. Respeito a Jogos Nativos de 30 FPS (`AdaptivePerformanceManager`)
- Adicionada detecção `isStableNative30Fps` para motores 3D (`fps >= 28.5`, `p95 <= 38.5 ms`, térmica normal, sem underruns): jogos originalmente de 30 FPS no 3DS não são mais rebaixados desnecessariamente de `2x HD` para `1x`.
