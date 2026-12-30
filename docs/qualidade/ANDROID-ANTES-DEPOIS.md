# Comparação Antes e Depois — Universal Emu Android (vs Mandarine)

**Data:** 2026-12-30  
**Dispositivo físico:** Motorola Edge 50 Pro (Android 16, ARM64, Snapdragon 7 Gen 3, Adreno 720, 11 GB RAM)  
**Condições comparáveis:** APK Release assinado vs APK Release assinado (e Mandarine `r1.2.1` Android no mesmo aparelho, mesma ROM de 3DS, modo paisagem).

## 1. Comparativo Principal — Nintendo 3DS (*Pokémon Ultra Moon*)

| Métrica | Mandarine `r1.2.1` | UE Anterior | UE Otimizado |
|---|---|---|---|
| **FPS médio** | 37,0 FPS (104% vel.) | 18,8 FPS (3x) / 17,7 FPS (2x) | **32,4 FPS (2x HD)** / **40,9–42,8 FPS (1x)** |
| **Frametime médio** | ~27 ms | 53,9 – 96,5 ms | **29,5 – 31,3 ms (2x HD)** / **21,9 ms (1x)** |
| **Frametime p95** | — | 52,9 ms | **33,5 – 36,6 ms (2x HD)** |
| **Resolução interna** | 4x (`1600×960`) | 3x (`1200×1440`) / 1x blocky | **2x HD (`800×960`)** (ajustável `1x–4x` no menu lateral) |
| **Backend gráfico** | Vulkan nativo | OpenGL ES 3.2 (chaves Citra incorretas) | OpenGL ES 3.2 (HW shaders + cache + `acc_mul=off` + `Linear`) |
| **RAM (TOTAL PSS)** | 753 MB | 999 – 1.024 MB | **760 – 784 MB** (-215 a -240 MB) |
| **Native Heap** | 314 MB | 541 MB | **462 MB** (-79 MB) |
| **Underruns de áudio** | 0 | 16.730 | **303 – 527** (-97%) |
| **Temperatura** | 37,0 °C (Status 0) | 37,0 °C (Status 0) | 38,0 °C (Status 0) |
| **Touchscreen 2ª tela** | Funcional | Quebrado | **Corrigido (`citra_touch_touchscreen=enabled` + `POINTER_COUNT`)** |
| **HUD / Menu gameplay** | Minimalista + menu lateral | Barras fixas + menu largo | **Minimalista (1 botão discreto) + menu lateral compacto** |

## 2. Métricas Globais do Aplicativo (Release ARM64)
- **Cold Start médio (5 ciclos):** `447,2 ms` | **Warm Start médio:** `83,8 ms`
- **10 ciclos consecutivos de memória:** PSS médio `176,30 MB` (delta `+1,03 MB`, zero vazamento nativo/EGL)
- **Validação automatizada:** `101/101` testes Rust (`0` warnings clippy host & ARM64) + `176/176` testes Flutter (`0` erros/avisos `flutter analyze`).
