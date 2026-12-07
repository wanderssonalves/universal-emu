---
name: clean-modular-ui
description: Design system minimalista, responsivo (Windows Desktop e Android Mobile) e modular em Flutter 3.34+ sem dependências desnecessárias.
---

# Clean Modular UI

## Princípio Visual
Interface limpa, escura por padrão (tema neutro grafite/carvão com acentos sutis), foco total nas capas dos jogos e tipografia legível. Sem efeitos visuais pesados ou pacotes de terceiros desnecessários no `pubspec.yaml`.

## Arquitetura de Pastas (`app/lib/`)
- `core/theme/` (cores, tipografia, espaçamentos)
- `core/bridge/` (wrappers gerados e serviços de comunicação com o Rust)
- `features/library/` (tela inicial, grid de capas, barra de busca, filtro dinâmico apenas pelos consoles instalados, modal de detalhes do jogo com seletor de disco e save states)
- `features/cores/` ("Loja de Cores" com abas por fabricante, botão de instalar/remover com barra de progresso em tempo real e indicador de status de BIOS)
- `features/player/` (tela de emulação em tela cheia com aspect ratio fiel, menu rápido overlay para Save/Load State, Fast-Forward e troca de disco)
- `features/settings/` (gerenciador de pastas de ROMs, importador de arquivos de BIOS com validação MD5/SHA-1, remapeamento de controles físicos e editor de layout dos controles touch)

## Responsividade Real
- **Desktop (`width >= 800px`):** `NavigationRail` lateral fixa, grid de capas com 4 a 7 colunas adaptativas, suporte completo a teclado e navegação por D-Pad/analógico de gamepads.
- **Mobile (`width < 800px`):** `NavigationBar` inferior com 3 abas (Biblioteca, Emuladores, Ajustes), grid de 2 a 3 colunas, controles virtuais touch translúcidos sobrepostos na tela de jogo (D-Pad, botões A/B/X/Y, L/R, Start/Select) com opção de ocultar automaticamente quando um controle Bluetooth/USB for detectado.
