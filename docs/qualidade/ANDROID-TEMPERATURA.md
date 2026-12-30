# Relatório Térmico e Gerenciamento Adaptativo — Universal Emu Android

**Data:** 2026-12-30  
**Dispositivo medido:** Motorola Edge 50 Pro (Android 16, API 36)

## 1. Arquitetura de Monitoramento Térmico (`ThermalManager` + `DeviceHardwareDetector.kt`)

Utiliza exclusivamente APIs públicas do Android (sem root, sem alteração de frequências, sem desativação de proteções térmicas do sistema):
- `PowerManager.currentThermalStatus` (`0 = NONE`, `1 = LIGHT`, `2 = MODERATE`, `3 = SEVERE`, `4+ = CRITICAL/EMERGENCY/SHUTDOWN`).
- `PowerManager.getThermalHeadroom(10)` (API >= 30) para detectar aproximação de throttling antes de quedas bruscas de desempenho.
- `PowerManager.isPowerSaveMode` e temperatura de bateria via `Intent.ACTION_BATTERY_CHANGED`.

### Regras de Mitigação Progressiva
| Condição Detectada | Nível `ThermalAdvice` | Ação do Sistema |
|---|---|---|
| Status `0–1`, bateria `< 41 °C`, headroom `< 0,80` | `normal` | Permite operação normal e recuperação gradual dentro do perfil |
| Status `2`, economia de bateria ativa, bateria `>= 41 °C` ou headroom `>= 0,80` | `caution` | Ativa `LowResourceUiMode` e suspende aumentos de escala |
| Status `3`, bateria `>= 44 °C` ou headroom `>= 0,95` | `throttle` | Reduz shaders/escala 3D via `AdaptivePerformanceManager`, aborta calibração e benchmarks automatizados |
| Status `>= 4` ou bateria `>= 47 °C` | `critical` | Mitigação imediata sem esperar janela de histerese; benchmarks bloqueados |

## 2. Medições Reais na Bancada Física

| Etapa Medida | Thermal Status | Temperatura Bateria | Nível Bateria | Observação |
|---|---:|---:|---:|---|
| Baseline inicial (antes dos ciclos) | `0` (Normal) | `36,0 °C` | `100%` | Sem throttling |
| Durante 10 ciclos de memória (`run_memory_cycles.ps1`) | `0` (Normal) | `36,0 °C` (todos os 10 ciclos) | `100%` | Estabilidade térmica total |
| Após 5 ciclos `benchmark_app.ps1` | `0` (Normal) | `36,0 °C` | `100%` | Nenhum alerta térmico |

## 3. Proteção em Benchmarks Automatizados
O script `tools/android-tests/run_memory_cycles.ps1` consulta `dumpsys thermalservice` e `dumpsys battery` antes de **cada ciclo** e interrompe automaticamente a execução se `thermalStatus >= 3` ou `batteryTempC >= 46,0 °C`.
