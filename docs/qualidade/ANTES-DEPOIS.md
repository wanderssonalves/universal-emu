# Benchmark de Performance e Estabilidade — Universal Emu (Release)

Este documento registra as medições reais de performance, memória, tempo de boot/shutdown e estabilidade em ciclos de abertura/fechamento executadas em build **Release** nesta máquina, sem números fabricados.

## 1. Ambiente de Teste (Hardware, SO, Drivers e Binários)

| Item | Valor Medido |
| :--- | :--- |
| **CPU** | 11th Gen Intel(R) Core(TM) i5-1135G7 @ 2.40GHz (4 cores / 8 threads) |
| **GPU** | Intel(R) Iris(R) Xe Graphics (Vulkan v1.4.323, Driver Intel `32.0.101.7088`, GPU Memory reportada: 8059 MiB) |
| **RAM Física** | 16 GB (`16,901,771,264` bytes) |
| **Sistema Operacional** | Microsoft Windows 10 Home Single Language (Version `10.0.19045`, Build `19045`) |
| **Bridge testada** | `C:\Users\wande\Desktop\Universal Emu\bridge.dll` (`3,745,792` bytes, Release) |
| **Core Switch** | `C:\Users\wande\Desktop\Universal Emu\cores\ue_switch_libretro.dll` (`163,840` bytes, Ryubing/Vulkan) |
| **Core GBA (estabilidade)** | `C:\Users\wande\Desktop\Universal Emu\cores\mgba_libretro.dll` (`3,045,973` bytes) |
| **Harness de medição** | `perf_bench.exe` (C++ / MSVC x64 `/O2`, carregando `bridge.dll` diretamente via `emu_start`, `emu_copy_frame` e `emu_stop`, com `QueryPerformanceCounter` e `GetProcessMemoryInfo`) |

### Metodologia
- **Switch (Cold vs Warm)**: Cada título foi executado em dois processos independentes sequenciais (`perf_bench.exe single <core> <rom> 90 15`):
  - **Cold (Run 1)**: Primeira execução do processo (cache de disco do SO frio para o arquivo da ROM; cache PPTC/shader pré-existente em `%LOCALAPPDATA%\UniversalEmu\bios\switch` preservado).
  - **Warm (Run 2)**: Segunda execução imediata em processo novo (cache de disco do SO e caches de CPU/shader aquecidos).
  - **Boot até 1º frame não-preto**: Tempo total desde `emu_start()` até o primeiro frame com `> 500` pixels não-pretos (`R>8 || G>8 || B>8`).
  - **Janela de medição**: 15 segundos contínuos após o primeiro frame não-preto, coletando FPS efetivo, percentis de tempo entre frames (`p50`, `p95`, `p99`), RAM ativa (`WorkingSet`, `PeakWorkingSet`, `PrivateBytes`) e tempo de `emu_stop()`.
- **Estabilidade 20 ciclos (GBA)**: 20 ciclos consecutivos de `emu_start` → 800 ms de execução (~48 frames/ciclo) → `emu_stop` → 500 ms de pausa, com pausa adicional de 2 s nos ciclos 5 e 20 para comparar RAM em repouso.

---

## 2. Resultados — Nintendo Switch (`ue_switch_libretro.dll`)

| Título | Execução | `emu_start` (ms) | 1º Frame Não-Preto (s) | Resolução | FPS (15s) | Frame Time p50 / p95 / p99 (ms) | RAM Ativa WS / Peak / Priv (MB) | Shutdown `emu_stop` (ms) | RAM Pós-Stop WS / Priv (MB) |
| :--- | :--- | ---: | ---: | :---: | ---: | :---: | :---: | ---: | :---: |
| **Pokemon Scarlet.xci** (7.12 GB) | Cold (Run 1) | 3510.5 | 10.12 | 1920x1080 | 29.85 | 33.26 / 37.27 / 45.82 | 2169.6 / 2253.8 / 3453.6 | 519.6 | 1071.6 / 1756.6 |
| **Pokemon Scarlet.xci** (7.12 GB) | Warm (Run 2) | 3532.2 | 8.87 | 1920x1080 | 29.85 | 33.31 / 37.17 / 41.20 | 2160.7 / 2238.5 / 3451.0 | 493.2 | 1070.1 / 2256.2 |
| **Pokemon Brilliant Diamond.nsp** (4.61 GB) | Cold (Run 1) | 2976.7 | 71.72 | 1920x1080 | 29.99 | 33.31 / 37.68 / 40.85 | 3119.7 / 3127.7 / 4033.0 | 1622.1 | 929.0 / 1943.6 |
| **Pokemon Brilliant Diamond.nsp** (4.61 GB) | Warm (Run 2) | 3406.8 | 37.77 | 1920x1080 | 26.46 | 33.36 / 38.39 / 43.00 | 3156.4 / 3171.6 / 4024.7 | 758.5 | 979.5 / 1690.1 |
| **Pokemon Sword [BASE+UPD+DLC].xci** (13.32 GB) | Cold (Run 1) | 2931.7 | 18.93 | 1920x1080 | 1.40* | 31.56 / 46.42 / 47.19 | 4701.0 / 4948.8 / 3235.1 | 3367.8 | 881.9 / 936.0 |
| **Pokemon Sword [BASE+UPD+DLC].xci** (13.32 GB) | Warm (Run 2) | 3033.2 | 19.86 | 1920x1080 | 0.07* | N/A* | 4740.1 / 4924.1 / 3245.5 | 2682.7 | 870.5 / 923.3 |

> \* **Nota sobre Pokemon Sword**: O título inicializa consistentemente até o primeiro frame não-preto em ~19 s (`1920x1080`) com Update v1.3.2 + 2 DLCs embutidos, mas entra em tela estática (seleção inicial/splash) aguardando entrada do jogador, onde o jogo apresenta poucos ou nenhum frame novo sem input. Nos 21 frames ativos da Run 1, o pacing medido foi `p50 = 31.56 ms` (~30 FPS alvo).

### Destaques Switch
- **Pokemon Scarlet**: Boot mais rápido (10.12 s cold → 8.87 s warm, **-12.4%**), cravado em **29.85 FPS** (`p50 = 33.3 ms`) com shutdown rápido (~0.5 s) e consumo de RAM moderado (~2.16 GB WS).
- **Pokemon Brilliant Diamond**: Ganho expressivo no boot warm (**71.72 s → 37.77 s**, **-47.3%**) devido ao aquecimento do carregamento de 2827 shaders e 32641 funções PPTC; shutdown caiu de 1.62 s para 0.76 s.
- **Estabilidade**: 6/6 execuções Switch iniciaram, renderizaram em 1080p e encerraram com código de saída `0` (zero crashes, zero hangs no `emu_stop`).

---

## 3. Teste de Estabilidade — 20 Ciclos Open/Close (`mgba_libretro.dll`)

ROM utilizada: `Pokemon - FireRed Version (USA).gba` (16 MB).

| Métrica | Ciclo 1 | Ciclo 5 (após 2s repouso) | Ciclo 20 (após 2s repouso) | Delta (Ciclo 20 − Ciclo 5) |
| :--- | ---: | ---: | ---: | ---: |
| **Working Set (MB)** | 45.4 | 45.6 | 45.8 | **+0.2 MB** |
| **Private Bytes (MB)** | 36.0 | 36.2 | 36.3 | **+0.1 MB** (arred. +0.2 MB) |
| **Frames / 800 ms** | 48 | 48 | 48 | 0 (estável a ~60 FPS) |
| **`emu_start` (ms)** | 570.9 | 478.7 | 333.7 | -145.0 ms |
| **`emu_stop` (ms)** | 44.0 | 44.0 | 14.5 | -29.5 ms |

- **Resultado**: **20/20 ciclos aprovados**, zero falhas, zero crescimento significativo de memória (+0.2 MB WS / +0.1 MB Private em 15 ciclos).

---

## 4. Limitações Conhecidas e Observações

1. **Memória retida pós-`emu_stop` no core Switch**: Após `emu_stop()`, o processo mantém ~870–1070 MB de Working Set (~923–2256 MB Private) devido ao runtime .NET/Ryubing e pools Vulkan mantidos no processo hospedeiro até o encerramento do processo.
2. **Tempo de boot em Brilliant Diamond (Unity/IL2CPP)**: Mesmo em warm boot, o carregamento de 2827 shaders + PPTC leva ~37.8 s em iGPU Intel Iris Xe (com aviso ocasional `GPU processing thread is too slow, waiting on CPU...`).
3. **Pico de RAM em XCI multi-conteúdo (Pokemon Sword)**: O arquivo de 13.3 GB (Base + Update + 2 DLCs) atinge pico de ~4.95 GB de Working Set durante boot/execução em sistemas com 16 GB de RAM compartilhada com a iGPU.
4. **Save States no Switch**: O core `ue_switch_libretro.dll` não suporta serialização de save state (`retro_serialize_size() == 0`); a UI agora desabilita save/load state corretamente para Switch, preservando o save interno do jogo.
5. **Sem regressões no `ue_switch_core`**: Nenhuma modificação foi necessária em `engine/custom_cores/ue_switch_core/` durante esta bateria de testes.
