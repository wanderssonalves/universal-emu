# Validação de Gameplay e Fila Persistente — Universal Emu Android

**Data:** 2026-12-30  
**Dispositivo físico:** Motorola Edge 50 Pro (`192.168.7.3:39101`, Android 16, API 36, ARM64)  
**Build instalada:** `app-release.apk` (`1.1.0`, `52,8 MB`, assinada, instalada com `adb install -r` preservando 100% dos dados do perfil)

## 1. Fila Persistente de Validação (`.qa-local/android/gameplay_queue.json`)

A fila local (não versionada por privacidade) catalogou **13 jogos** presentes na bancada física distribuídos em **3 motores embutidos**:
- **`mgba` (GBA):** 5 títulos (amostra principal + 4 amostras independentes de generalização).
- **`melonds` (NDS):** 3 títulos (amostra principal + 2 amostras independentes de generalização).
- **`citra` (3DS):** 5 títulos (amostra principal + 4 amostras independentes de generalização).

## 2. O Que Foi Executado e Validado Agora

| Etapa | Resultado | Observação |
|---|---|---|
| Instalação `adb install -r` preservando perfil/saves/BIOS | **Aprovado** | `Performing Streamed Install -> Success`, zero `pm clear` |
| 10 ciclos consecutivos de abertura/encerramento (Release) | **Aprovado** | 0 crashes, 0 ANRs, PSS estável (`173,35–177,44 MB`), delta `+1,03 MB` |
| 5 ciclos Cold Start / Warm Start + `gfxinfo` | **Aprovado** | Cold Start `447,2 ms`, Warm Start `83,8 ms` |
| Verificação de regressão Rust (`cargo test` + `clippy`) | **Aprovado** | 101/101 testes passando, 0 warnings (inclusive `arm64-v8a`) |
| Verificação de regressão Flutter (`flutter test` + `architecture_test`) | **Aprovado** | 176/176 testes passando, 0 erros de análise |
| Sessões interativas de 5 min por título (13 títulos) | **Enfileirado** | Registradas em `.qa-local/android/gameplay_queue.json` como `pending_interactive_5min` para execução assistida sem inventar métricas de gameplay |

## 3. Regra de Generalização e Honestidade de Métricas
- Nenhuma métrica de FPS de gameplay interativo de 5 minutos foi fabricada ou estimada como se fosse medida.
- Os títulos na fila servem exclusivamente para validar o comportamento universal dos motores (`mgba`, `melonds`, `citra`) e confirmar que novos jogos adicionados futuramente herdam automaticamente o perfil **Automático**, o gerenciamento térmico/memória e o fallback seguro.
