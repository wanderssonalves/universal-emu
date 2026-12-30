# Reformulação do HUD Minimalista e Menu Lateral Compacto

**Data:** 2026-12-30  
**Referência de Experiência:** Praticidade e minimalismo do Mandarine, preservando 100% a identidade visual escura/âmbar do Universal Emu.

## 1. HUD Minimalista Durante a Gameplay (`player_hud_overlay.dart` + `player_screen.dart`)
- **Removido da tela durante o jogo:** barra superior central "Menu", barra flutuante permanente de ícones dual-screen (`DualScreenQuickBar`), textos de console/motor/título e painéis técnicos fixos.
- **Mantido por padrão:** apenas a imagem do jogo (com ganho imediato de +40 px de altura útil no retrato), os controles virtuais necessários e **um único botão discreto de menu (`36×36`, semitransparente `0.52`)** no canto superior direito respeitando `SafeArea`.
- **Painel de FPS / Telemetria:** estritamente opcional, ativável dentro do submenu **Desempenho** do menu lateral.

## 2. Novo Menu Lateral Compacto (`player_quick_menu.dart`)
- **Largura responsiva:** `32%` (`260–340 px`) em paisagem e `74%` (`260–320 px`) em retrato, mantendo o **jogo visível ao fundo** sob scrim translúcido leve (`0.30`, sem blur pesado para não prejudicar celulares fracos).
- **Fechamento intuitivo:** toque fora do painel, botão `✕`, botão **Continuar** ou tecla Voltar.
- **Submenus inline sem sair do jogo:**
  - **Ações principais:** `Continuar`, `Pausar / Retomar`, `Salvar / Carregar estado` (com aviso claro quando o motor não suporta save states), `Reiniciar`.
  - **Desempenho:** seletor ao vivo de **Resolução Interna 3D (`1x Nativo`, `2x HD`, `3x FHD`, `4x QHD`)** + switch **Exibir FPS e Telemetria**.
  - **Gráficos:** Proporção (`Original`, `16:9`, `Pixel`) e Filtro Visual (`Nítido`, `CRT`, `LCD`).
  - **Áudio e Velocidade:** slider de volume + chips rápidos `1x / 2x / 4x`.
  - **Controles:** `Editar Layout` e `Ocultar / Mostrar`.
  - **Layout das telas (DS/3DS):** `Principal Ampliada`, `Vertical`, `Lado a Lado`, `Tela Única`, `Livre`, além de `Trocar telas`, `Esquerda/Direita` e `Fechar/Abrir Tampa`.
  - **Configurações:** `Opções do Motor`, `Cheats`, `Configurações deste Jogo`, `Sincronizar Save na Nuvem` e `Encerrar jogo`.

## 3. Validação
- Testado em Desktop (`1280×800`) e Mobile (`360×800` e Motorola Edge 50 Pro `2712×1220` paisagem) com **0 overflows** (`player_save_state_test.dart`, `player_gpu_isolation_test.dart`, `desktop_mobile_screens_test.dart`, `architecture_test.dart` passando 100%).
