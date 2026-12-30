# Relatório de Memória e Estabilidade — Universal Emu Android

**Data:** 2026-12-30  
**Dispositivo medido:** Motorola Edge 50 Pro (Android 16, ARM64, APK Release `1.1.0`)

## 1. Teste de 10 Ciclos Consecutivos de Abertura e Encerramento (`run_memory_cycles.ps1`)

| Ciclo | Launch (ms) | TOTAL PSS (MB) | Native Heap (MB) | EGL mtrack (MB) | Térmica |
|---:|---:|---:|---:|---:|---|
| 1 | 616 | 175,35 | 23,69 | 93,57 | 0 (36,0 °C) |
| 2 | 476 | 176,55 | 21,57 | 93,57 | 0 (36,0 °C) |
| 3 | 495 | 176,21 | 20,85 | 93,57 | 0 (36,0 °C) |
| 4 | 438 | 177,28 | 22,22 | 93,57 | 0 (36,0 °C) |
| 5 | 572 | 177,44 | 20,72 | 93,57 | 0 (36,0 °C) |
| 6 | 414 | 177,02 | 20,67 | 93,57 | 0 (36,0 °C) |
| 7 | 435 | 176,64 | 20,92 | 93,57 | 0 (36,0 °C) |
| 8 | 472 | 173,35 | 17,40 | 93,57 | 0 (36,0 °C) |
| 9 | 523 | 176,80 | 21,75 | 93,57 | 0 (36,0 °C) |
| 10 | 470 | 176,38 | 20,76 | 93,57 | 0 (36,0 °C) |

### Análise de Vazamento
- **PSS médio:** `176,30 MB` | **Mínimo:** `173,35 MB` | **Máximo:** `177,44 MB`
- **Variação Ciclo 1 → Ciclo 10:** **`+1,03 MB`** (estável dentro do ruído de alocação do GC/ART).
- **Native Heap:** caiu de `23,69 MB` no ciclo 1 para `20,76 MB` no ciclo 10 (**zero vazamento nativo**).
- **EGL mtrack:** constante em exatamente `93,57 MB` em todos os 10 ciclos (**zero retenção de superfícies/texturas EGL**).

## 2. Mecanismos Implementados de Orçamento Dinâmico e Pressão de Memória
- **Orçamento de `imageCache` por tier de RAM (`MemoryPressureManager`):**
  - 2 GB (`Muito baixo`): `20 MB` / 40 capas / `cacheWidth = 180 px`
  - 3 GB (`Baixo`): `32 MB` / 64 capas / `cacheWidth = 220 px`
  - 4–5 GB (`Intermediário`): `56 MB` / 100 capas / `cacheWidth = 280 px`
  - 8–12 GB (`Alto` / `Muito alto`): `96 MB` / 160 capas / `cacheWidth = 360 px`
- **Integração com Android `onTrimMemory(level)`:** `MainActivity.kt` encaminha eventos de pressão de memória do sistema via `EventChannel("universal_emu/memory_pressure")`, acionando limpeza automática de caches Flutter a partir de `TRIM_MEMORY_RUNNING_LOW` e limpeza agressiva em `TRIM_MEMORY_RUNNING_CRITICAL`.
- **Limpeza pré-boot de cores 3D:** `PlayerSessionController` libera caches de imagens invisíveis antes de inicializar motores 3D (`dolphin`, `citra`, `ppsspp`, `flycast`, `mupen64plus_next`, `pcsx2`) ou em celulares de entrada.
- **Ciclos entre motores pesados (PS2 / Dreamcast / 3DS):** limpeza de caches + descarte determinístico de `_adaptiveTimer`, `_raTimer`, `VideoTextureController` e `NativeBridge.stop()` no `dispose()`. Validação de 10 ciclos consecutivos dentro de sessões PS2/Dreamcast permanece **pendente de ROMs PS2/Dreamcast** na bancada atual.
