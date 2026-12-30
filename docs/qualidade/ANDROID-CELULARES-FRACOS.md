# Otimização para Celulares Fracos (Entrada e Intermediários)

**Prioridade de Engenharia:** Dispositivos de 2 GB, 3 GB e 4 GB de RAM (Snapdragon de entrada, MediaTek Helio, Unisoc, Exynos de entrada) têm prioridade máxima na arquitetura adaptativa do Universal Emu.

## 1. Modo de Baixo Consumo de Recursos (`LowResourceUiMode` + `MemoryPressureManager`)

Ativado automaticamente quando:
- O dispositivo é classificado em `Muito baixo` ou `Baixo`;
- O Android reporta `ActivityManager.isLowRamDevice == true`;
- O modo de Economia de Bateria está ativo ou o estado térmico atinge `>= 2`;
- O usuário escolhe o perfil **Celular fraco** ou **Econômico**.

### Otimizações na Interface Flutter
- **Decodificação reduzida de capas:** `GameCard` e `HeroBanner` usam `cacheWidth: MemoryPressureManager.instance.coverDecodeWidth` (`180 px` em 2 GB RAM, `220 px` em 3 GB, `280 px` em 4 GB, `360 px` em 8+ GB) em vez de decodificar capas em resolução nativa completa.
- **Qualidade de filtro adaptativa:** `FilterQuality.low` em modo de baixo recurso, reduzindo custo de rasterização na GPU/Skia/Impeller.
- **Orçamento dinâmico de `imageCache`:**
  - `<= 2,4 GB RAM` / `Muito baixo`: **20 MB** (40 entradas).
  - `<= 3,5 GB RAM` / `Baixo`: **32 MB** (64 entradas).
  - `<= 5,5 GB RAM` / `Intermediário`: **56 MB** (100 entradas).
  - `> 5,5 GB RAM`: **96 MB** (160 entradas).
- **Resposta nativa a `onTrimMemory`:** o Android envia eventos via `EventChannel("universal_emu/memory_pressure")`; a partir de `TRIM_MEMORY_RUNNING_LOW (10)` caches de imagens são limpos, e a partir de `RUNNING_CRITICAL (15)` também libera imagens vivas não essenciais.
- **Pré-alívio antes de jogos 3D:** ao iniciar qualquer motor 3D ou em dispositivos de entrada, `PlayerSessionController` chama `releaseNonEssentialCaches(...)` antes do boot do core Libretro.

### Otimizações na Emulação
- **Escala interna 1x protegida:** mesmo que o usuário selecione *Qualidade* acidentalmente em um celular de entrada, o resolvedor de política trava a escala em `1x` para evitar OOM e congelamento.
- **Buffer de áudio conservador (`96–128 ms`):** reduz estalos/underruns em CPUs com jitter de agendamento.
- **Frameskip controlado (`modo 1 ou 2`):** aplicado apenas em motores compatíveis quando o frametime excede a janela de segurança.
- **Seleção de motor leve compatível com saves:** `CorePerformancePolicies.suggestCoreForExtension(...)` sugere cores leves (ex.: `gambatte`, `picodrive`) em aparelhos `Muito baixo` apenas quando não há saves incompatíveis existentes.

## 2. Separação Honesta de Evidências

| Tipo de Evidência | Escopo Validado | Status |
|---|---|---|
| **Simulação controlada** (`SimulatedDevicePreset`) | 2 GB Low-RAM, 3 GB Unisoc, 4 GB Snapdragon em `adaptive_performance_test.dart` e `performance_profile_test.dart` | **Validado** (testes automatizados passando) |
| **Medição física real** | Motorola Edge 50 Pro (12 GB RAM, Android 16) — valida ausência de vazamentos, startup e estabilidade do APK Release | **Medido** |
| **Medição física em celulares de 2–4 GB reais** | MediaTek Helio / Unisoc / Snapdragon 4xx/6xx físicos | **Pendente validação em hardware real** (scripts reutilizáveis prontos em `tools/android-tests/`) |
