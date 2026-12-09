# Universal Emu — Direção de Design

> Fonte visual oficial: [Figma — Universal Emu Design System](https://www.figma.com/design/HWzFiZYa4IDR4khUyFdn9e)
> Referências exportadas: `docs/design/figma/`

## POV (5 linhas)

1. **Console Archive**: um arquivo de hardware, não um dashboard.
2. Carvão quente e papel/off-white no lugar de azul-neon e vidro.
3. Tipografia editorial (Space Grotesk) + mono técnico (JetBrains Mono) para dados.
4. Um único acento — Ember `#E8A33D` — reservado a ação, foco e estado ativo.
5. Cores de console entram só como sinal pequeno (borda, código, glyph), nunca como fundo.

## Paleta

| Token | Hex | Uso |
|---|---|---|
| `bg` | `#0E0D0B` | Fundo principal |
| `surface` | `#171512` | Cards, painéis, sidebar elevada |
| `surfaceAlt` | `#1F1C18` | Hover, dropdown, elevação sutil |
| `sidebar` | `#12100E` | Rail de navegação |
| `border` | `#2E2A24` | Divisores e contornos |
| `borderSubtle` | `#221F1A` | Divisores internos |
| `text` | `#F2EDE4` | Texto principal |
| `textMuted` | `#A39B8D` | Metadados |
| `textDisabled` | `#6B645A` | Desabilitado |
| `accent` | `#E8A33D` | Ação / foco (Ember) |
| `accentBright` | `#F0B45C` | Hover do acento |
| `accentSoft` | `#3A2A14` | Fundo de chip ativo |
| `onAccent` | `#141008` | Texto sobre o acento |
| `success` | `#7FB069` | Core OK / save |
| `danger` | `#D96C5F` | Erro / remover |
| `warning` | `#E8C547` | BIOS pendente |
| `info` | `#7C93A8` | Informação neutra |

## Tipografia

| Papel | Família | Tamanho / peso |
|---|---|---|
| Display | Space Grotesk | 96 / 700, tracking −2 |
| H1 | Space Grotesk | 40 / 700 |
| H2 | Space Grotesk | 28 / 700 |
| H3 | Space Grotesk | 22 / 500 |
| Título | Inter | 16 / 600 |
| Corpo | Inter | 15 / 400 |
| Caption | Inter | 12 / 400 |
| Label / Mono | JetBrains Mono | 11 / 500, tracking +1.5 |

Fontes empacotadas offline em `app/assets/fonts/` (licenças OFL incluídas).

## Espaço, raios, elevação e movimento

- Grid base **4px**; escala `4 · 8 · 12 · 16 · 24 · 32 · 48 · 64`.
- Raios `4 · 8 · 12 · 16` (cards usam 12; nunca 24+).
- Elevação: sombras **pretas** discretas (0–3 níveis). Proibido glow colorido.
- Foco: anel de **2px** com o acento + offset (não brilho difuso).
- Movimento: `120ms` feedback, `180ms` hover/foco, `240ms` transição; `easeOutCubic`.

## Implementação

- Tokens: `app/lib/core/theme/tokens.dart` (`AppPalette`, `Spacing`, `Radii`,
  `AppTypography`, `Elevation`, `Motion`, `AppTokens` ThemeExtension).
- Tema: `app/lib/core/theme/app_theme.dart` (consome os tokens; `AppColors`
  mantém aliases legados apontando para a nova paleta).
- `neonCardDecoration` foi mantido por compatibilidade, mas agora renderiza
  borda + sombra preta sutil e anel de foco — **sem glow**.
- Fontes declaradas em `app/pubspec.yaml`.

## Fase 1 — concluída

- [x] `tokens.dart` criado e registrado como `ThemeExtension`.
- [x] `app_theme.dart` refatorado para tokens + fontes.
- [x] Fontes offline empacotadas (Space Grotesk, Inter, JetBrains Mono).
- [x] `neonCardDecoration` sem glow; foco com anel de 2px.
- [x] Glow do rail, do chip de sistema e do fundo ambiente removidos.
- [x] `flutter analyze` sem erros; `flutter build windows` OK; testes passando.
- [x] Screenshot: `docs/design/screens/phase1-library.png`.

## Fase 2 — concluída

- [x] Marca oficial **Monograma UE** em SVG: `app/assets/brand/ue_mark.svg`.
- [x] Versão mono (1 cor): `ue_mark_mono.svg`.
- [x] Ícone de app (tile Ember): `ue_appicon.svg`.
- [x] Widgets `BrandMark` e `BrandLockup` em `app/lib/core/widgets/brand_mark.dart`.
- [x] Aplicada no header (botão Menu) e no drawer ("Universal Emu" + tagline).
- [x] Favicon web + ícones 192/512 + maskable atualizados.
- [x] Ícone do Windows (`app_icon.ico`) e launcher Android (`mipmap-*`) regenerados.
- [x] Metadados web (`index.html` / `manifest.json`) com nome e cores da marca.
- [x] Screenshot: `docs/design/screens/phase2-menu.png`.

> Observação: o app não possui splash nativo; a marca é aplicada no shell
> (header/drawer) e nos ícones do sistema. Uma splash dedicada pode entrar na
> Fase 3 junto com o novo shell.

## Próximas fases

- Fase 3: shell/navegação (rail, topbar, footer de atalhos).
- Fase 4: biblioteca (hero, cards, filtros, empty state).
- Fase 5: detalhe, player HUD, cores, settings, conquistas.
- Fase 6: movimento e polimento.
- Fase 7: QA, screenshots antes/depois e build final.
