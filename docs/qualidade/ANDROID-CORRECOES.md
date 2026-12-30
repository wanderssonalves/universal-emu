# Correções Implementadas Nesta Auditoria

1. **Enquadramento Seguro do Viewport no Modo Retrato (`app/lib/features/player/player_screen.dart`):**
   - **Problema:** Em telas altas como o Motorola Edge 50 Pro (`1220×2712`), o viewport do jogo ficava atrás da barra superior (`Menu` / `DualScreenQuickBar`) e atrás dos botões `L`, `R`, `2x` e `RW`, impedindo inclusive o toque nos botões inferiores da tela sensível ao toque do Nintendo DS / 3DS.
   - **Correção:** Reservado espaço seguro no topo (`46 px`) e na base (`42%` da altura) no modo retrato quando os controles virtuais estão ativos, garantindo **zero sobreposição** em GBA, DS, 3DS e demais consoles.

2. **Prevenção de Abertura Indesejada do Teclado ao Sair do Jogo (`top_bar.dart` e `library_screen.dart`):**
   - **Problema:** Ao pressionar Voltar (`KEYCODE_BACK`) para sair de um jogo no Android, o `TextField` da barra de busca na Home recebia foco automático e abria o teclado virtual.
   - **Correção:** `FocusNode(skipTraversal: true)` + `onTapOutside` no campo de busca móvel e `FocusManager.instance.primaryFocus?.unfocus()` antes de iniciar qualquer jogo.

3. **4 Perfis Reais de Desempenho (`app/lib/core/settings/performance_profile.dart`, `graphics_tab.dart`, `per_game_settings.dart`):**
   - Implementados **Econômico**, **Equilibrado**, **Desempenho** e **Qualidade** aplicados diretamente via `NativeBridge.setHwAccel` e `NativeBridge.setCoreResolution` antes do boot de cada jogo (com override por jogo).

4. **Painel de Desempenho ao Vivo (`performance_hud.dart`, `MainActivity.kt` `getRuntimeTelemetry`, `player_quick_menu.dart`):**
   - Overlay compacto opcional (ativável no Menu Rápido ou em Ajustes → Gráficos) exibindo FPS real, frametime (ms), resolução, backend ativo, RAM PSS real (`Debug.getPss()`), frames descartados e estado térmico real (`PowerManager.getCurrentThermalStatus()`), com cópia rápida em JSON.

5. **Importação e Exportação de Saves por Jogo + Backup `.zip` no Android (`game_save_porter.dart`, `SafRomImporter.kt`):**
   - Adicionados botões **Importar Save** e **Exportar** na aba Saves de cada jogo e suporte SAF completo (`CreateDocument` / `OpenMultipleDocuments`) no Android.

6. **Infraestrutura Reutilizável de Testes (`tools/android-tests/`):**
   - Criados `device_check.ps1`, `build_and_install_release.ps1` e `benchmark_app.ps1`.
