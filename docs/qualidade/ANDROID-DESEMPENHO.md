# Relatório de Desempenho — Universal Emu Android (Release ARM64)

**Data:** 2026-12-30  
**Dispositivo medido:** Motorola Edge 50 Pro (Snapdragon 7 Gen 3 `SM7550`, Adreno 720, 11 GB RAM, Android 16)  
**Build:** `app-release.apk` (`1.1.0`, ARM64 assinado, **Release vs. Release**)

## 1. Medições Reais de Inicialização e Renderização (Shell Flutter Release)

| Métrica | Valor Medido (Release) | Detalhes da Amostra |
|---|---|---|
| **Cold Start médio (5 ciclos)** | **447,2 ms** | `437, 529, 422, 411, 437 ms` (`am start -W -S`) |
| **Cold Start médio (10 ciclos memória)** | **491,1 ms** | `616, 476, 495, 438, 572, 414, 435, 472, 523, 470 ms` |
| **Warm Start médio (5 ciclos)** | **83,8 ms** | `74, 90, 75, 81, 99 ms` |
| **Memória TOTAL PSS final** | **185,1 MB** (`189.521 KB`) | `dumpsys meminfo` após 5 ciclos |
| **Native Heap final** | **18,2 MB** (`18.656 KB`) | Inclui runtime Flutter + `libbridge.so` |
| **Crashes / ANRs** | **0 / 0** | Verificado via `logcat` |

> [!NOTE]
> As métricas de `gfxinfo` capturadas durante o benchmark de cold start refletem apenas os 3 primeiros frames de boot da interface Flutter (`50th: 30ms`, `95th: 36ms`) e **não** representam FPS de gameplay emulado. O FPS real do emulador e o frametime p95/p99 de cada motor são coletados exclusivamente pelo `PerformanceHudOverlay` e pelo `AdaptivePerformanceManager` via `emu_get_perf_counters` (Rust FFI) durante sessões ativas.

## 2. Instrumentação de Desempenho Ao Vivo (`PerformanceHudOverlay`)

Durante a gameplay, o usuário pode ativar o painel leve e opcional exibindo:
- **FPS real do motor** (medido por `frameId` único entregue, nunca confundido com FPS da UI);
- **Velocidade percentual de emulação** (relativa ao `targetFps` original do conteúdo);
- **Frametime médio e p95**;
- **RAM PSS** (via `Debug.MemoryInfo` no Android) e **Estado Térmico**;
- **Backend gráfico**, **resolução interna** e **motor em execução**;
- **Perfil adaptativo ativo**, **tier detectado**, **frames pulados**, **underruns de áudio** e **último ajuste automático realizado**.

## 3. Scripts Reutilizáveis para Qualquer Celular Android
- `tools/android-tests/collect_hardware_baseline.ps1`
- `tools/android-tests/run_memory_cycles.ps1`
- `tools/android-tests/benchmark_app.ps1`
- `tools/android-tests/build_and_install_release.ps1`
