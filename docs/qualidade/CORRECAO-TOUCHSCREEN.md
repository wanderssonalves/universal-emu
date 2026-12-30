# Correção do Touchscreen da Segunda Tela (Nintendo DS / 3DS)

**Data:** 2026-12-30

## 1. Causas Raiz Identificadas na Auditoria End-to-End

Auditamos toda a cadeia: `Toque Android → Flutter Listener → DualScreenViewport → mapLocalToLibretroPointer → FFI → Rust input_cb.rs → Core Libretro`.

Encontramos **duas falhas críticas** que impediam o funcionamento do touchscreen na segunda tela:

1. **Chave `citra_touch_touchscreen` desabilitada por padrão no Citra Android:**
   - A inspeção direta de `libcitra_libretro_android.so` revelou a opção `Simulate touchscreen interactions with touchscreen; disabled|enabled` (`citra_touch_touchscreen`), cujo padrão é **`disabled`**.
   - Enquanto `citra_touch_touchscreen` permanecia `disabled`, o core ignorava completamente todos os eventos `RETRO_DEVICE_POINTER` enviados pelo frontend.
   - **Correção:** `engine/libretro_host/src/callbacks/core_defaults.rs` agora define `citra_touch_touchscreen => "enabled"`, `citra_mouse_touchscreen => "disabled"` (no Android) e `citra_render_touchscreen => "disabled"`.
2. **`RETRO_DEVICE_ID_POINTER_COUNT` (`id = 3`) ausente no callback Rust:**
   - Em `engine/libretro_host/src/callbacks/input_cb.rs`, o match de `RETRO_DEVICE_POINTER` (`device = 6`) respondia apenas `id = 0 (X)`, `id = 1 (Y)` e `id = 2 (PRESSED)`, retornando `0` para `id = 3 (COUNT)`.
   - Motores que consultam `POINTER_COUNT` antes de ler o toque interpretavam `0` dedos na tela.
   - **Correção:** Implementado `3 /* RETRO_DEVICE_ID_POINTER_COUNT */ => i16::from(live_pressed || pulse_pressed)` com teste unitário em `callbacks/tests.rs`.

## 2. Mapeamento de Coordenadas e Multitoque (`DualScreenViewport`)
- O `Listener` na tela inferior converte coordenadas locais `(localPos)` relativas ao retângulo exato da segunda tela (`bottomRect.size`) para coordenadas normalizadas sobre `profile.bottomUv` (`320×240` centralizado no 3DS / `256×192` no DS) e então para a faixa Libretro `-32767..+32767`.
- Suporta toque curto, pressionamento contínuo, arrastar, soltar (`onPointerUp`) e cancelamento (`onPointerCancel`), liberando o toque com segurança para que nunca fique preso.
- Permite multitoque simultâneo com os controles virtuais (`MobileTouchControls` não bloqueia áreas vazias sobre a tela inferior).
