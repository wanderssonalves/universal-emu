# Universal_Emu — Quadro do Swarm

- **Projeto principal:** `C:\Users\wande\.gemini\antigravity\scratch\universal-emu`
- **Instalação de referência:** `C:\Users\wande\Desktop\Universal Emu`
- **Branch / HEAD inicial:** `main` (`5f9f3cc`)
- **Meta:** Qualidade comercial 10/10 nas 10 dimensões com evidências comprovadas.

## Agentes e Responsabilidades

| Agente | Papel | Área exclusiva | Estado |
|---|---|---|---|
| `coordinator` | Coordenador | `docs/qualidade/SWARM.md`, integração, Git, build final | Concluído |
| `ab-saves-bridge` | A+B — Dados, Saves e Ponte | `engine/libretro_host/`, `engine/bridge/`, `app/lib/core/bridge/` | Concluído e verificado (#73) |
| `g-catalog-security` | G — Catálogo e Segurança | `engine/core_manager/`, `engine/library/`, `cores_catalog.json`, `app/assets/cores_catalog.json`, `installer/` | Concluído e verificado (#68) |
| `ef-ui-player` | E+F — Interface, Player e Ajustes | `app/lib/main.dart`, `app/lib/features/`, `app/test/` | Concluído e verificado (#76) |
| `cd-switch-perf` | C+D — Switch e Desempenho | `engine/custom_cores/ue_switch_core/`, `docs/qualidade/ANTES-DEPOIS.md` | Concluído e verificado (#79) |
| `h-qa-auditor` | H — Qualidade Independente | `docs/qualidade/{COMPATIBILIDADE,TESTES,RELEASE}.md` (somente leitura no código) | Concluído (#80) |

## Ondas
- **Onda 0:** Inventário de ambiente, hashes, tabela de 27 motores e baseline de desempenho (`h-qa-auditor`, `cd-switch-perf`).
- **Onda 1 (P0.1/P0.2/P0.3):** Save states confiáveis ponta a ponta, persistência sem perda/exemplos falsos, extração segura de ZIP/cores (`ab-saves-bridge`, `g-catalog-security`, `ef-ui-player`).
- **Onda 2–5 & Validação:** Desempenho/estabilidade 20 ciclos, UI/acessibilidade, testes automatizados, documentação completa e pacote Release limpo.
