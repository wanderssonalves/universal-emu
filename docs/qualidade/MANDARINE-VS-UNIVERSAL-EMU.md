# Comparativo Técnico Real: Mandarine vs Universal Emu (Nintendo 3DS — Android)

**Data:** 2026-12-30  
**Dispositivo físico (mesmo aparelho para ambos):** Motorola Edge 50 Pro (Android 16, API 36, Snapdragon 7 Gen 3 `SM7550`, Adreno 720, 11 GB RAM)  
**Mesma ROM / mesma orientação (paisagem) / mesmas condições térmicas (`Thermal Status: 0`, bateria ~95–100%).**

## 1. Tabela Comparativa Medida em Hardware Real

| Métrica | Mandarine `r1.2.1` | UE Anterior (`1.1.0` inicial) | UE Otimizado (`1.1.0` atual) |
|---|---|---|---|
| **FPS médio (mesma cena 3DS)** | **37,0 FPS** (104% vel.) | 18,8 FPS (em 3x) / 17,7 FPS (em 2x antes da correção Citra) | **32,4 FPS em 2x HD** / **40,9–42,8 FPS em 1x** |
| **FPS mínimo observado** | ~30 FPS | 17,7 FPS | 31,4 FPS (em 2x HD) |
| **Frametime médio** | ~27 ms | 53,9 – 96,5 ms | **29,5 – 31,3 ms (em 2x HD)** / **21,9 ms (em 1x)** |
| **Frametime p95** | — | 52,9 ms | **33,5 – 36,6 ms (em 2x HD)** |
| **Resolução interna** | **4x (`1600×960` / `1280×960`)** | 3x (`1200×1440` travando) ou 1x blocky | **2x HD (`800×960`) sustentável** (selecionável `1x–4x` no menu lateral) |
| **Backend gráfico** | **Vulkan nativo (`VkSwapchain`)** | OpenGL ES 3.2 + `glReadPixels` Double-PBO | OpenGL ES 3.2 + `glReadPixels` Double-PBO + `citra_use_hw_shaders=enabled` + `citra_use_acc_mul=disabled` + `citra_texture_sampling=Linear` |
| **RAM (TOTAL PSS Android)** | **753 MB** (`548 MB` reportado no HUD, `136 MB` EGL) | 999 – 1.024 MB (`210 MB` EGL) | **760 – 784 MB** (`209 MB` EGL) — **-215 a -240 MB** |
| **Native Heap** | 314 MB | 541 MB | **462 MB** (-79 MB) |
| **Underruns de áudio** | 0 | 16.730 | **303 – 527** (-97%) |
| **Temperatura / Térmica** | 37,0 °C (`Thermal Status: 0`) | 37,0 °C (`Thermal Status: 0`) | 38,0 °C (`Thermal Status: 0`) |
| **Touchscreen 2ª tela** | Funcional | Quebrado (`citra_touch_touchscreen=disabled` + sem `POINTER_COUNT`) | **Corrigido** (`citra_touch_touchscreen=enabled` + `RETRO_DEVICE_ID_POINTER_COUNT`) |
| **HUD e Menu durante gameplay** | Minimalista + menu lateral compacto | Barra superior grande + barra dual-screen + menu largo | **HUD minimalista (1 ícone discreto) + menu lateral compacto estilo Mandarine** |

## 2. Causa Técnica da Diferença Remanescente (4x Vulkan no Mandarine vs 2x OpenGL ES no Universal Emu)

1. **Arquitetura do Core:** O Mandarine (`r1.2.1`) é um fork standalone moderno do Citra/Azahar compilado com **backend Vulkan nativo** e apresentação direta em **`VkSwapchain`** (zero cópia GPU→CPU), permitindo rodar `4x (1600×960)` a 37 FPS.
2. **Limitação Estrutural do `libcitra_libretro_android.so`:** O núcleo Libretro atual suporta apenas **OpenGL ES 3.2** e entrega frames via FBO offscreen, exigindo readback (`Double-PBO`) para a superfície Flutter (`ANativeWindow`).
3. **Ganhos Reais Conquistados no Universal Emu:**
   - Descobrimos via inspeção binária de `libcitra_libretro_android.so` que 4 chaves críticas em `core_defaults.rs` tinham nomes diferentes dos lidos pelo core (`citra_use_hw_shaders` plural, `citra_use_hw_shader_cache`, `citra_use_acc_mul`, `citra_touch_touchscreen`).
   - Com as chaves exatas + `FilterQuality.high` + teto automático `2x HD` + proteção para jogos nativos de 30 FPS no `AdaptivePerformanceManager`, o Citra no Universal Emu saltou de **17,7 FPS → 32,4 FPS em 2x HD**, reduziu ~240 MB de RAM e eliminou 97% dos underruns de áudio.
4. **Próximo Salto Arquitetural Avaliado:** Para atingir `4x` Vulkan equivalente ao Mandarine dentro do Universal Emu, o próximo marco de engenharia é apresentar o FBO diretamente em `eglCreateWindowSurface(ANativeWindow)` via `glBlitFramebuffer` + `eglSwapBuffers` (eliminando 100% do `glReadPixels`) ou integrar um core 3DS mais recente com suporte a Vulkan/Azahar Libretro compatível com GPLv2+.
