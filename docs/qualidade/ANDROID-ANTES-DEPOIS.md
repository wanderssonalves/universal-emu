# Comparativo Antes vs Depois — Motorola Edge 50 Pro (Android 16)

| Métrica | Antes (Baseline v1.1.0) | Depois (Build Otimizada) | Diferença |
|---|---|---|---|
| FPS médio (GBA / DS / 3DS) | 60.0 / 60.0 / ~55-60 FPS | 60.0 / 60.0 / ~55-60 FPS | Mantida fluidez com `ANativeWindow Zero-Copy` + enquadramento retrato limpo |
| Frametime p99 (UI Launch) | 93 ms | 57 ms | -36 ms (-38.7%) |
| RAM (Repouso / Após 3DS) | 167.4 MB / 318.3 MB | 182.4 MB / 318.3 MB | Sem vazamento progressivo em `EGL mtrack` |
| CPU | Big+Prime affinity + LTO + NEON | Big+Prime affinity + LTO + NEON | Mantido |
| Temperatura (Thermal Status) | Status 0 (CPU 56-58°C) | Status 0 (CPU 52-56°C) | Estável, sem throttling |
| Tempo de inicialização (Cold) | 762 ms | 544.7 ms (média 10×) | -217.3 ms (-28.5%) |
| Tempo de inicialização (Warm) | 164 ms | 101.7 ms (média 10×) | -62.3 ms (-38.0%) |
| Consumo de bateria | 42% (carregando) | Estável (sem `spin_loop` ativo) | Perfil `Econômico` disponível para menor consumo |
