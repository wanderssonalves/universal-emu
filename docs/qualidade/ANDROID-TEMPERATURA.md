# Monitoramento Térmico e Bateria — Motorola Edge 50 Pro

- **Hardware:** Snapdragon 7 Gen 3 (`SM7550`), sem root/overclock, proteção térmica do sistema integralmente preservada.
- **Limiares térmicos do dispositivo (`dumpsys thermalservice`):**
  - `skin` throttling severo: `50.0°C` / shutdown `95.0°C`
  - `CPU0` throttling: `95.0°C` / `GPU0` throttling: `102.0°C`
  - `battery` throttling: `80.0°C`
- **Leituras reais registradas durante os testes:**
  - **Estado inicial (aparelho carregando AC em 42%):** bateria `47.0°C`, skin `49.6°C`, CPU `56–58°C`, GPU `55.2°C`, `Thermal Status: 0`.
  - **Após bateria de testes GBA + DS + 3DS:** bateria `41.0°C`, skin `43.5°C`, CPU `52–56°C`, GPU `48–50°C`, `Thermal Status: 0` (sem throttling térmico).
- **Mitigações ativas no app:**
  - Resolução interna padrão `1x` em motores 3D no Android (`Equilibrado` / `Desempenho`).
  - `Smart Readback Skip` e ausência de `spin_loop` ativo no `worker_loop.rs` Android.
  - Exposição em tempo real de `PowerManager.getCurrentThermalStatus()` no **Painel de Desempenho**.
