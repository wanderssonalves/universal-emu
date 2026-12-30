# Desempenho Android — Motorola Edge 50 Pro

## Metodologia
- Builds compilados em **Release** (`flutter build apk --release --target-platform android-arm64` + `cargo ndk --release`).
- Medições coletadas diretamente no aparelho físico via `adb shell am start -W`, `dumpsys meminfo`, `dumpsys gfxinfo` e `dumpsys thermalservice`.
- Nenhum dado do usuário foi apagado (`adb install -r`).

## Métricas de Inicialização e Interface (10 Ciclos)
| Métrica | Baseline (v1.1.0) | Pós-Otimização | Diferença |
|---|---|---|---|
| Cold Start (média 10 ciclos) | 762.0 ms | 544.7 ms | -217.3 ms (-28.5%) |
| Warm Start (média 10 ciclos) | 164.0 ms | 101.7 ms | -62.3 ms (-38.0%) |
| Frametime p99 (UI Launch) | 93 ms | 57 ms | -36 ms (-38.7%) |
| RAM em Repouso (TOTAL PSS) | 167.4 MB | 182.4 MB | +15.0 MB (cache/perfis) |

## Uso de Memória por Sessão de Emulação (Motorola Edge 50 Pro)
| Estado | Native Heap | EGL mtrack | TOTAL PSS | TOTAL RSS |
|---|---|---|---|---|
| Home (Repouso inicial) | 17.4 MB | 93.6 MB | 167.4 MB | 308.3 MB |
| GBA em gameplay (`mgba`) | 49.5 MB | 151.5 MB | 331.6 MB | 470.6 MB |
| Após sair do GBA | 35.5 MB | 147.0 MB | 256.1 MB | 394.8 MB |
| Nintendo DS (`melonds`) | 319.0 MB | 156.7 MB | 639.4 MB | 776.1 MB |
| Após sair do DS | 31.0 MB | 147.0 MB | 247.1 MB | 383.7 MB |
| Nintendo 3DS (`citra`) | 425.3 MB | 202.3 MB | 786.8 MB | 922.7 MB |
| Após sair do 3DS | 105.6 MB | 147.0 MB | 318.3 MB | 454.5 MB |

> **Conclusão sobre memória (PS2/Dreamcast/3DS):** `EGL mtrack` estabiliza em ~147 MB após a primeira alocação de `SurfaceTexture`/Impeller e **não cresce** entre trocas consecutivas de console (`GBA -> DS -> 3DS`), descartando vazamento progressivo de superfícies EGL.
