# Otimização Universal e Adaptativa — Universal Emu Android

**Data:** 2026-12-30  
**Regra de Engenharia Aplicada:** 100% das otimizações atuam em camadas universais (motor, backend gráfico, bridge FFI/Rust, áudio, memória, térmica e interface Flutter). Nenhuma otimização depende de nome de jogo, nome de arquivo de ROM, franquia, caminho ou modelo específico de aparelho.

## 1. Camadas Otimizadas

### 1.1 Bridge Rust / FFI (`engine/bridge` & `engine/libretro_host`)
- **Contadores numéricos zero-JSON (`emu_get_perf_counters`):** expõe `audio_underruns`, `readback_skips`, `last_frame_time_us` e `target_fps` diretamente via ponteiros primitivos C-ABI em `engine/bridge/src/ffi/emulation.rs`, eliminando serialização JSON no caminho quente de telemetria.
- **Buffer de áudio dinâmico (`emu_set_audio_buffer_ms`):** ajusta o alvo de preenchimento do ring buffer (`32..=180 ms`, padrão `80 ms` Android / `64 ms` Desktop) e monitora transições de underrun sem locks no callback `cpal` (`engine/libretro_host/src/audio.rs`).
- **Frameskip adaptativo controlado (`emu_set_auto_frameskip`):** permite alternar em tempo real entre desligado (`0`), inteligente (`1`, máx. 1 skip) e agressivo (`2`, máx. 2 skips) no loop do worker (`engine/libretro_host/src/session/worker_loop.rs`), respeitando limites de estabilidade.
- **Renderização Zero-Copy Android:** `ANativeWindow` / `SurfaceTexture` pull direto do framebuffer convertido em Rust sem alocações por frame na UI thread.

### 1.2 Gerenciador Adaptativo em Tempo Real (`AdaptivePerformanceManager`)
- Janela deslizante de 120 amostras com cálculo real de **FPS**, **velocidade percentual da emulação** (sempre relativa ao FPS original do conteúdo — nunca forçando 60 FPS em jogos de 30 FPS), **frametime médio, p95 e p99**.
- **Histerese + Cooldown:** degrada apenas após 3 janelas consecutivas abaixo da meta (`< 92%` de velocidade, `p95 > 1,32× alvo`, throttling térmico ou underruns sustentados) com intervalo mínimo entre ajustes (12 s padrão) para impedir oscilações.
- **Escada ordenada de mitigação segura:**
  1. Desativa shader/filtro opcional (`CRT`/`LCD`).
  2. Reduz escala interna 3D (`2x -> 1x`) quando suportado pelo motor.
  3. Aumenta buffer de áudio (`+24 ms`, até `160 ms`) em caso de underruns.
  4. Ativa frameskip controlado (`0 -> 1 -> 2`) apenas em motores compatíveis.
- **Reversão automática (Rollback):** se o frametime p95 piorar mais de 15% após um ajuste, o gerenciador reverte automaticamente para o parâmetro anterior.
- **Recuperação gradual:** quando há folga térmica e de desempenho (`>= 98,5%`, `p95 <= 1,08× alvo`, térmica normal), restaura qualidade gradualmente dentro do teto do perfil.

### 1.3 Seleção Automática de Backends e Fallback Seguro (`CorePerformancePolicies`)
- Cache de falhas indexado por `(coreId, hardwareFingerprint)` (nunca por nome de jogo).
- Após 2 falhas consecutivas de contexto/renderização no backend acelerado, o motor faz fallback automático para o backend seguro (ex.: `Software`), evitando loops infinitos de crash.

### 1.4 Perfis Disponíveis para o Usuário (`PerformanceProfileId`)
Todos os **7 perfis** foram implementados com efeito real no motor e na interface:
1. **Automático (Recomendado)** — padrão para novas instalações (preserva preferências salvas de usuários existentes).
2. **Econômico** — foco em bateria e temperatura.
3. **Celular fraco** — foco em 2–4 GB RAM, resolução 1x, UI enxuta e áudio sem estalos.
4. **Equilibrado** — balanço entre qualidade e estabilidade.
5. **Desempenho** — foco em 100% da velocidade original e baixa latência.
6. **Qualidade** — resolução 2x HD em hardware capaz (com proteção automática contra OOM em aparelhos de entrada).
7. **Personalizado** — respeita ajustes manuais sem intervenção do supervisor em tempo real.

## 2. Validação Automatizada Executada
- `cargo check --workspace` — **OK**
- `cargo test --workspace --locked` — **101 passed, 0 failed**
- `cargo clippy --workspace --all-targets -- -D warnings` — **0 warnings**
- `cargo ndk -t arm64-v8a clippy -p bridge -- -D warnings` — **0 warnings**
- `flutter analyze --no-fatal-infos lib test` — **0 errors, 0 warnings**
- `flutter test` — **176 passed, 0 failed** (incluindo `architecture_test.dart`, `performance_profile_test.dart` e `adaptive_performance_test.dart`)
