# Comparação Antes e Depois — Universal Emu Android

**Data:** 2026-12-30  
**Condições Comparáveis:** Ambas as medições executadas no mesmo aparelho físico (Motorola Edge 50 Pro, Android 16, ARM64) com **APK Release assinado** (nunca Debug vs. Release). Métricas ainda não medidas em sessão interativa de 5 minutos por motor estão explicitamente marcadas como *Pendente medição em gameplay*.

## 1. Comparação Global do Aplicativo Android (Release vs. Release)

| Métrica | Antes (Baseline `ee70484` / Release) | Depois (`1.1.0` Otimização Universal / Release) | Diferença / Status |
|---|---|---|---|
| Detecção automática de hardware (CPU/GPU/RAM/Térmica) | Inexistente (configuração estática) | `DeviceHardwareDetector.kt` + `DeviceCapabilities` (5 tiers) + `PerformanceProfiler` | **Implementado** |
| Perfis de desempenho com efeito real | 4 perfis estáticos (padrão `Equilibrado`) | **7 perfis** (padrão `Automático` p/ novas instalações + `Celular fraco` + `Personalizado`) | **+3 perfis + auto-detecção** |
| Supervisão adaptativa em tempo real (p95/p99, histerese, rollback) | Inexistente | `AdaptivePerformanceManager` + `ThermalManager` + `MemoryPressureManager` | **Implementado e testado** |
| Contadores de telemetria FFI (Rust → Dart) | Sem contadores numéricos de underrun/skip | `emu_get_perf_counters` zero-JSON + `emu_set_audio_buffer_ms` + `emu_set_auto_frameskip` | **Implementado (0 warnings)** |
| `hwAccelN64Psp` padrão (`AppSettings` / `SettingsScreen`) | `false` (caía em software se não alterado) | `true` (aceleração GPU ativa + fallback seguro) | **Corrigido** |
| Orçamento dinâmico de `imageCache` + `onTrimMemory` | Fixo (padrão Flutter, sem `cacheWidth`) | `20–96 MB` por tier + `cacheWidth` (`180–360 px`) + `EventChannel` `onTrimMemory` | **Implementado** |
| **Cold Start médio (5 ciclos Release)** | `447–550 ms` (faixa anterior) | **447,2 ms** (`437, 529, 422, 411, 437 ms`) | **Estável / Rápido** |
| **Warm Start médio (5 ciclos Release)** | `~90 ms` | **83,8 ms** (`74, 90, 75, 81, 99 ms`) | **-6,9%** |
| **RAM PSS média (10 ciclos)** | — | **176,30 MB** (`min 173,35 / max 177,44 MB`, delta `+1,03 MB`) | **Zero vazamento** |
| **Native Heap (10 ciclos)** | — | **20,76 MB** no ciclo 10 (início `23,69 MB`) | **Sem crescimento progressivo** |
| **Temperatura (10 ciclos)** | `38,0 °C` (Thermal Status 0) | **36,0 °C** (Thermal Status 0 em todos os ciclos) | **Estável** |
| **Testes automatizados (Rust + Flutter)** | 101 Rust + ~168 Flutter | **101 Rust + 176 Flutter** (`0` falhas, `0` warnings clippy/analyze) | **+8 novos testes adaptativos** |

## 2. Tabela Padrão por Motor (Status de Medição)

| Métrica | Antes | Depois | Diferença |
|---|---|---|---|
| FPS médio (gameplay 5 min por motor) | Pendente linha de base interativa | Pendente validação interativa (`.qa-local/android/gameplay_queue.json`) | Não fabricado |
| Velocidade de emulação (%) | Pendente linha de base interativa | Monitorado ao vivo via `emu_get_perf_counters` | Instrumentado |
| Frametime p95 / p99 | Não medido | Calculado ao vivo em `AdaptivePerformanceManager` + HUD | Instrumentado |
| RAM média / máxima (app 10 ciclos) | Não medido em 10 ciclos | `176,30 MB` / `177,44 MB` (delta `+1,03 MB`) | Medido em hardware real |
| Temperatura | `38,0 °C` (Status 0) | `36,0 °C` (Status 0) | `-2,0 °C` (estável) |
| Latência / Buffer de áudio | Fixo (`80 ms` Android) | Dinâmico (`32–180 ms`) + contador lock-free de underruns | Adaptativo |
| Tempo de abertura (Cold / Warm) | — | `447,2 ms` / `83,8 ms` | Medido em hardware real |
| Tempo de encerramento | — | Limpeza determinística (`dispose` + cancelamento de timers) | Validado em 10 ciclos |

## 3. Validações Pendentes em Outros Aparelhos
- Medições físicas em celulares de entrada reais (2–4 GB RAM, Unisoc / MediaTek Helio / Snapdragon 4xx/6xx) utilizando os scripts reutilizáveis de `tools/android-tests/`.
- Execução das sessões interativas de 5 minutos por título catalogadas em `.qa-local/android/gameplay_queue.json`.
