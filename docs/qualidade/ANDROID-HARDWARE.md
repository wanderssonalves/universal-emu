# Detecção Automática de Hardware — Universal Emu Android

**Data da medição:** 2026-12-30  
**Versão validada:** `1.1.0` (`versionCode=2`, APK Release ARM64 assinado)

## 1. Arquitetura de Detecção Implementada

A detecção é executada exclusivamente via APIs públicas do Android e medições locais rápidas, sem root e sem tabelas fixas de modelos de aparelhos:

- **Camada Kotlin (`DeviceHardwareDetector.kt` + `MainActivity.kt`):**
  - **CPU:** ABI primária/suportadas, contagem de núcleos, separação entre núcleos de desempenho (`perfCores`) e eficiência (`effCores`), frequências disponíveis via `/sys/devices/system/cpu/*/cpufreq/cpuinfo_max_freq`, suporte a `NEON` (ARM64).
  - **GPU:** Versão OpenGL ES (`glEsMajor.glEsMinor`), versão e feature level do Vulkan (`vulkanVersion`, `vulkanLevel`), suporte a `HardwareBuffer` (`API >= 26`).
  - **Memória:** RAM física total, RAM disponível (`ActivityManager.MemoryInfo`), flag `isLowRamDevice`, `memoryClass`, `largeMemoryClass`, tamanho de página do sistema (`Os.sysconf(_SC_PAGESIZE)`), e canal reativo `universal_emu/memory_pressure` ligado a `onTrimMemory(level)`.
  - **Sistema & Térmica:** Android release / SDK, resolução e taxa de atualização da tela, armazenamento disponível, nível/temperatura de bateria, `PowerManager.currentThermalStatus`, `getThermalHeadroom(10)` e `isPowerSaveMode`.
- **Camada Dart (`DeviceCapabilities`, `HardwareDetector`, `PerformanceProfiler`):**
  - Classificação multifatorial em **5 perfis de capacidade** (`Muito baixo`, `Baixo`, `Intermediário`, `Alto`, `Muito alto`) combinando RAM (0–30 pts), CPU/NEON/frequência (0–35 pts), GPU/GLES/Vulkan/HardwareBuffer (0–20 pts), micro-calibração medida (0–15 pts) e penalidades térmicas/bateria/pressão de memória.
  - Micro-calibração curta (~25–40 ms) em `Isolate.run` (não bloqueia o startup), salva em `hardware_calibration.json`, invalidada automaticamente quando muda o fingerprint do hardware/SO ou a versão do app, e ignorada se o estado térmico for severo (`>= 3`).

## 2. Bancada Física Medida (Hardware Real)

| Propriedade | Valor Medido (ADB / API Android) | Origem |
|---|---|---|
| Aparelho | Motorola Edge 50 Pro (`motorola edge 50 pro`) | Medido em hardware real |
| Sistema | Android 16 (API 36) | Medido em hardware real |
| ABI | `arm64-v8a` (NEON nativo) | Medido em hardware real |
| SoC | Qualcomm Snapdragon 7 Gen 3 (`SM7550`) | Medido em hardware real |
| Topologia CPU | 8 núcleos (`4× 1.80 GHz` + `3× 2.40 GHz` + `1× 2.63 GHz`) | Medido em hardware real |
| GPU / API | Adreno 720 — OpenGL ES 3.2 (`0x30002`) + Vulkan 1.3 | Medido em hardware real |
| RAM Física / Disponível | `11.298 MB` (~11,0 GB) / `4.543,6 MB` livres no teste | Medido em hardware real |
| Tela | `1220×2712`, `450 dpi` | Medido em hardware real |
| Alinhamento ELF | Páginas compatíveis com 16 KiB (`cargo ndk` + NDK 28.2) | Verificado no build |
| Estado Térmico / Bateria | `Thermal Status: 0`, Bateria `100%` @ `36,0 °C` | Medido em hardware real |
| Classificação Automática | **Muito alto** | Calculado por `DeviceCapabilities.classifyTier()` |

## 3. Perfis Simulados para Validação de Políticas (Simulação Controlada)

> [!NOTE]
> Os perfis abaixo são **simulações controladas** via `SimulatedDevicePreset` em testes automatizados (`app/test/core/adaptive_performance_test.dart`). Eles validam a lógica de classificação, orçamentos de memória e políticas de motor — **não substituem** validação física em celulares de entrada reais.

| Preset Simulado | RAM | CPU / Clock | GPU | Tier Classificado | Validação |
|---|---|---|---|---|---|
| `entry2GbLowRam` | 2 GB (`isLowRamDevice=true`) | 4 núcleos (1,6 GHz) | GLES 3.0, sem Vulkan | **Muito baixo** | Simulação controlada (teste passando) |
| `entry3GbUnisoc` | 3 GB | 8 núcleos (1,8 GHz) | GLES 3.2, Vulkan lvl 0 | **Baixo** | Simulação controlada (teste passando) |
| `mid4GbSnapdragon` | 4 GB | 8 núcleos (2,2 GHz) | GLES 3.2 + Vulkan lvl 1 | **Intermediário** | Simulação controlada (teste passando) |
| `high8GbDimensity` | 8 GB | 8 núcleos (2,6 GHz) | GLES 3.2 + Vulkan lvl 1 | **Alto** | Simulação controlada (teste passando) |
| `flagship12Gb` | 12 GB | 8 núcleos (3,2 GHz) | GLES 3.2 + Vulkan lvl 1 | **Muito alto** | Simulação controlada (teste passando) |
