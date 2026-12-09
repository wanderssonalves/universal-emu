# PROMPT — Redesign de UI/UX do Universal Emu (HUD, Biblioteca e Fluxo)

Copie o bloco abaixo inteiro e cole no chat do Antigravity (workspace `universal-emu`).

O design system já foi criado e aprovado no Figma — **não recrie**. Consuma os valores documentados abaixo e as imagens em `docs/design/figma/`. O Figma está autenticado, mas o plano Starter pode bloquear novas chamadas MCP por limite de uso; nesse caso siga com os tokens deste documento.

---

## Papel

Você é **Design Director + Engenheiro Flutter sênior** especializado em interfaces de jogos, launchers e HUDs 10-foot (Big Picture). Você tem liberdade para tomar decisões de arte, mas responde por cada pixel e por não quebrar nada do produto.

## Missão

Redesenhar **completamente a aparência e o fluxo** do Universal Emu — shell/navegação, biblioteca, detalhe do jogo, HUD in-game, telas de cores, configurações, conquistas/XP e estados vazios — no workspace:

`C:\Users\wande\.gemini\antigravity\scratch\universal-emu`

O objetivo é tirar o aspecto genérico de "dashboard de IA" (neon azul, glow, cards de vidro, gradientes roxo/azul, tipografia default) e transformar o app em um **hub de emulação premium, com identidade própria, legível a 3 metros de distância e com fluxo de controle impecável**.

## Contexto real (leia antes de tocar em qualquer arquivo)

- App Flutter em `app/` (desktop Windows + Android + web), motor Rust em `engine/` via FFI.
- Tema atual: `app/lib/core/theme/app_theme.dart` (`AppColors`, `AppTheme.dark()`, `neonCardDecoration`) — **é exatamente o visual a ser substituído**.
- Branding por console já existe: `app/lib/core/theme/console_branding.dart` (`ConsoleBrand`, `ConsoleGlyph`, cores/glyph por core). **Refine e preserve esse sistema**, não jogue fora.
- Shell/layout: `app/lib/core/widgets/app_layout.dart` (sidebar, topbar, footer de atalhos, `AppSection`).
- Telas: `app/lib/features/library/library_screen.dart`, `cores/cores_screen.dart`, `player/player_screen.dart`, `settings/settings_screen.dart`.
- Widgets: `features/library/widgets/game_card.dart`, `hero_banner.dart`, `game_detail_sheet.dart`, `settings/widgets/gamepad_diagram.dart`, `ryujinx_controller_config.dart`.
- Estado atual (commits recentes): Steam Big Picture mode, RetroAchievements + XP, capas automáticas, filtros de console só quando há jogo do sistema, navegação por controle.
- Assets: `app/assets/logo.png`, `app/assets/cores_catalog.json`.

### Invariantes — NÃO QUEBRE

1. Nenhuma alteração em `engine/` que mude ABI/FFI ou possa gerar `panic`. Se precisar, só leitura.
2. Nenhum link/download de ROM, BIOS ou core protegido. Nada de conteúdo pirata.
3. Preserve 100% da funcionalidade: adicionar jogo, drag-and-drop, capas automáticas, filtros por sistema instalado, conquistas/XP, navegação por controle, fullscreen, player.
4. Mantenha os nomes/assinaturas públicas de `NativeBridge` e dos modelos (`GameItem`, `CoreItem`, etc.).
5. Não invente dados falsos nem mock permanente. Estados vazios devem ser reais e úteis.
6. `flutter analyze` sem erros novos; `flutter build windows` deve continuar passando.
7. Ao final de cada fase, **commit no git** com mensagem `feat(ui): ...`.

## Skills obrigatórias (instaladas globalmente)

Use todas, nesta ordem de trabalho:

| Skill | Caminho | Como usar |
|---|---|---|
| **impeccable** | `C:\Users\wande\.gemini\antigravity\skills\impeccable` | Rode `scripts\impeccable.cmd context` uma vez; depois `/audit`, `/polish`, `/animate` (leia `reference/audit.md`, `polish.md`, `animate.md`, `craft-floor.md`). |
| **ui_ux_pro_max** | `C:\Users\wande\.gemini\antigravity\skills\ui_ux_pro_max` | Design system **já gerado** — use só para consultar guidelines/checklists. Se precisar rodar: `scripts\search.py "<briefing>" --design-system --stack flutter --persist -p "Universal Emu"`. **Sem Python**, leia direto `data/stacks/flutter.csv`, `data/styles.csv`, `data/colors.csv`, `data/typography.csv`, `data/ux-guidelines.csv`. |
| **frontend-design** | `C:\Users\wande\.gemini\antigravity\skills\frontend-design` | A estética já está definida (Console Archive). Use para **executar** o POV com rigor, não para escolher outro. |
| **ui-design** | `C:\Users\wande\.gemini\antigravity\skills\ui-design` | Valide alinhamento, grid, espaçamento, hierarquia, foco e prevenção de erros visuais (`references/validations.md`, `patterns.md`). |
| **clean-modular-ui** (local) | `universal-emu\.agent\skills\clean-modular-ui` | Respeite a modularização de widgets e a separação core/features. |

## Design system já aprovado (fonte da verdade)

**Direção escolhida:** Console Archive — carvão quente, papel/off-white, editorial + mono, acento único "Ember".

**Figma:** [Universal Emu — Design System](https://www.figma.com/design/HWzFiZYa4IDR4khUyFdn9e) (página `01 · Design System`, boards `00 · Cover` … `07 · Player HUD`).
**Screenshots locais:** `docs/design/figma/` (`00-cover.png`, `05-buttons.png`, `05-game-card.png`, `06-logo-*.png`, `07-library.png`, `07-game-detail.png`, `07-player-hud.png`).

**Paleta (tokens):**
| Token | Hex | Uso |
|---|---|---|
| `bg` | `#0E0D0B` | Fundo principal |
| `surface` | `#171512` | Cards e painéis |
| `surfaceAlt` | `#1F1C18` | Elevação sutil |
| `border` | `#2E2A24` | Divisores |
| `borderSubtle` | `#221F1A` | Divisores internos |
| `text` | `#F2EDE4` | Texto principal |
| `textMuted` | `#A39B8D` | Metadados |
| `accent` | `#E8A33D` | Ação / foco (Ember) |
| `accentSoft` | `#3A2A14` | Fundo de chip ativo |
| `success` | `#7FB069` | Core OK / save |
| `danger` | `#D96C5F` | Erro / remover |
| `warning` | `#E8C547` | BIOS pendente |

**Tipografia:** display **Space Grotesk** (Bold/Medium), leitura **Inter**, metadados **JetBrains Mono**. Escala: display 96 / h1 40 / h2 24 / body 16 / caption 12.

**Espaço & raios:** grid 4px; escala 4/8/12/16/24/32/48/64; raios **4/8/12/16** (nunca 24+ em cards).

**Elevação & movimento:** sombras pretas discretas (0–3 níveis); 120ms feedback, 180ms foco/hover, 240ms transição; `easeOutCubic`; respeitar reduce-motion.

**Identidade:** usar o conceito **Monograma UE** (U em Ember + E em off-white, cantos 24%) como logo principal; **Cartridge** como símbolo alternativo; **Disc/Play** para favicon. Funciona em 1 cor e a 16px.

**Regra:** se algum valor acima conflitar com o board do Figma, o board vence — mas não gaste chamadas MCP só para conferir.

## Plugin MCP (Figma) — usar com parcimônia

- Servidor configurado: `figma-remote`, já autenticado (expira em 2027-03-09).
- **O board já existe**: não crie outro arquivo nem outro design system.
- Use no máximo o necessário: `figma_get_current_context`, `get_design_context`, `get_variable_defs` para confirmar um token específico, e `use_figma` apenas para ajustes pontuais.
- **Se retornar "Figma MCP tool call limit"**: pare de chamar o MCP e siga com este documento + `docs/design/figma/`.
- Para exportar a logo sem MCP: abra o board no Figma, selecione o logo → **Copy as SVG**; ou gere o SVG equivalente em código a partir das medidas do board.

## Direção de arte (anti-"cara de IA")

**Proibido:**
- Glow/neon em tudo, bordas azul-ciano brilhantes, `boxShadow` colorido por padrão.
- Gradientes roxo→azul, glassmorphism, cards translúcidos com blur.
- Cantos excessivamente arredondados (nada de 20–30px em tudo), sombras difusas em cada card.
- Fonte default (Inter/Roboto/system) como display; emojis como ícones; "hero" centralizado genérico.
- Mais de **uma** cor de destaque por tela (fora as cores de console).

**Obrigatório:**
- A direção já está decidida: **Console Archive**. Não reabra a escolha nem misture territórios. Declare o POV em 5 linhas antes do código, coerente com a paleta/tipografia acima.
- Grid de **4/8px**, escala tipográfica modular, hierarquia clara (display → h1–h4 → body → caption/mono).
- Contraste WCAG AA (4.5:1 texto; 3:1 texto grande). Foco visível com anel de 2px + offset (não glow).
- Cores de console vindas de `console_branding.dart` usadas com **disciplina** (borda/realce pequeno, nunca fundo inteiro).
- Ícones desenhados/vetoriais coerentes; nada de emoji.
- Movimento contido: 120/180/240ms, `easeOutCubic`, respeitar reduce-motion.
- Estados: hover, focus, pressed, disabled, loading (skeleton), empty, error — todos desenhados.

## Entregáveis por fase

### Fase 0 — Auditoria e direção (não pule)
1. Ler os arquivos-chave e rodar o app (`cd app && flutter run -d windows`).
2. Rodar `impeccable /audit` e listar os 10 problemas visuais/UX mais graves com evidência (arquivo + linha + screenshot).
3. Comparar o estado atual com o board aprovado (`docs/design/figma/`) e listar o que diverge.
4. Entregar: `docs/design/DIRECTION.md` (POV, paleta, tipografia, grid, motion — copiando os tokens aprovados) e `docs/design/AUDIT.md` (antes/depois planejado).

### Fase 1 — Tokens e tipografia
- Criar `app/lib/core/theme/tokens.dart`: `Spacing`, `Radii`, `Colors` semânticas, `Typography`, `Elevation`, `Motion`.
- Refatorar `app_theme.dart` para consumir tokens e expor `ThemeExtension` semântico (surface, surfaceAlt, textMuted, accent, danger…).
- Empacotar fontes em `app/assets/fonts/` e declarar no `pubspec.yaml` (offline, sem google_fonts em runtime).
- Substituir `neonCardDecoration` por decorações discretas baseadas em tokens.

### Fase 2 — Identidade e logo
- Use o conceito **Monograma UE** aprovado no board `06 · Identidade` (referência em `docs/design/figma/06-logo-monogram.png` e `06-logo-applications.png`).
- Produzir em SVG: logo principal, versão mono, símbolo/favicon, lockup horizontal e **ícone por console** no padrão do `ConsoleGlyph`.
- Salvar em `app/assets/brand/` e aplicar em splash, sidebar, about e favicon web.
- A logo deve ser geométrica, memorável, funcionar a 16px e em 1 cor — sem "robô", sem gradiente, sem lettering genérico.
- **Não gaste chamadas MCP** para isso: gere o SVG em código com as medidas do board (tile com raio 24% do lado, barras do U/E em 9% da largura, acento Ember).

### Fase 3 — Shell e navegação
- Reconstruir `app_layout.dart`: sidebar compacta, topbar com busca, footer de atalhos de controle contextual, indicador de seção ativa com acento único.
- Big Picture (≥1280px): tipografia maior, menos itens por linha, espaçamento generoso, foco evidente.
- Mobile/estreito: navegação inferior/rail, alvos ≥44px.

### Fase 4 — Biblioteca (coração do produto)
- `hero_banner.dart`: destaque editorial (não carrossel genérico), 1 jogo em foco, metadados legíveis.
- `game_card.dart`: capa com proporção fixa, fallback elegante, hover/focus, badge de sistema discreto, progresso/última sessão.
- Grid responsivo (2/3/4/6 colunas), filtros só para sistemas com jogo instalado, chips discretos.
- Empty state real com CTA de adicionar jogo + drag-and-drop evidenciado.

### Fase 5 — Detalhe, player HUD, cores, settings
- `game_detail_sheet.dart`: painel lateral/inferior com hierarquia, ações claras (Jogar, BIOS, capa, remover).
- `player_screen.dart`: HUD in-game minimalista — overlay que aparece/some, não compete com o jogo, atalhos de controle, FPS/áudio discretos, quick menu.
- `cores_screen.dart`: status de core (instalado/BIOS/funcional) com semântica visual clara.
- `settings_screen.dart`: seções escaneáveis, controle/teclado, BIOS, conquistas; nada de paredão de cards.
- Conquistas/XP: apresentação premium (não gamificação infantil).

### Fase 6 — Movimento e polimento
- Rodar `impeccable /animate` e `/polish`.
- Transições de seção, foco, abertura de detalhe, entrada de HUD; nada gratuito.
- Revisar 100% dos estados e o fluxo completo: abrir → biblioteca → filtrar → detalhe → jogar → HUD → sair → voltar.

### Fase 7 — QA e entrega
- `flutter analyze` e `flutter build windows`.
- Testar com mouse/teclado **e** controle (navegação por foco).
- Screenshots antes/depois em `docs/design/screens/`.
- Commits por fase; atualizar `.exe` do desktop se o projeto tiver script de bundle.

## Critérios de aceite

- [ ] Nenhuma ocorrência de glow neon/gradiente roxo-azul/glassmorphism no app.
- [ ] Paleta, tipografia e espaçamento vêm de tokens (zero cor hardcoded fora de `tokens.dart`).
- [ ] Foco de controle visível e consistente em **todas** as telas.
- [ ] Biblioteca, filtros, capas, conquistas, player e settings funcionando como antes.
- [ ] Big Picture legível a distância e fluido com controle.
- [ ] Logo SVG nova aplicada (sidebar/splash/about/favicon web).
- [ ] Contraste AA verificado; alvos ≥44px no mobile.
- [ ] `flutter analyze` limpo e build Windows OK.
- [ ] `docs/design/DIRECTION.md`, `AUDIT.md` e screenshots antes/depois entregues.

## Formato da resposta

1. **POV em 5 linhas** + paleta/tipografia/grid escolhidos.
2. **Plano por fase** com arquivos que serão tocados.
3. Execução fase a fase, mostrando diffs relevantes e screenshots.
4. **Checklist final** preenchido.
5. Pergunte apenas o que for bloqueante (ex.: fonte licenciada ausente). **Não** pergunte sobre Figma: o board já existe e os tokens estão neste documento.

## Comandos de referência

```powershell
# App
cd C:\Users\wande\.gemini\antigravity\scratch\universal-emu\app
flutter pub get
flutter run -d windows
flutter analyze
flutter build windows

# Impeccable
C:\Users\wande\.gemini\antigravity\skills\impeccable\scripts\impeccable.cmd context
C:\Users\wande\.gemini\antigravity\skills\impeccable\scripts\impeccable.cmd shot <rota>

# UI/UX Pro Max (se Python disponível)
python "C:\Users\wande\.gemini\antigravity\skills\ui_ux_pro_max\scripts\search.py" "emulator game hub premium dark editorial" --design-system --stack flutter --persist -p "Universal Emu"
```
