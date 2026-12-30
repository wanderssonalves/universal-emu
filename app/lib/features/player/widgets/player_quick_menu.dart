import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../player_screen.dart';
import 'dual_screen_viewport.dart';

enum _SideSection {
  none,
  saveStates,
  performance,
  graphics,
  audio,
  controls,
  dualLayout,
  more,
}

/// Compact, Mandarine-inspired slide-over side menu for gameplay.
/// Keeps the live game visible in the background, uses inline submenus, and
/// avoids heavy blur so entry-level Android phones remain smooth.
class PlayerQuickMenu extends StatefulWidget {
  final ConsoleBrand brand;
  final String gameTitle;
  final bool isMobile;
  final FocusScopeNode menuFocusScope;
  final bool paused;
  final bool canSaveState;
  final Set<int> busySlots;
  final Map<int, DateTime> slotSavedAt;
  final int thumbVersion;
  final String Function(int slot) thumbPathForSlot;
  final bool showVirtualControls;
  final AspectMode aspect;
  final FilterMode filter;
  final double volume;
  final double speed;
  final List<String> discs;
  final int activeDisc;
  final VoidCallback onClose;
  final VoidCallback onTogglePause;
  final VoidCallback onReset;
  final VoidCallback onShakeOrTouch;
  final VoidCallback onOpenAchievements;
  final VoidCallback? onOpenCoreOptions;
  final VoidCallback? onOpenCheats;
  final VoidCallback? onOpenPerGameSettings;
  final VoidCallback onEditTouchLayout;
  final VoidCallback onToggleVirtualControls;
  final void Function(int slot) onSaveSlot;
  final void Function(int slot) onLoadSlot;
  final void Function(AspectMode mode) onAspectChanged;
  final void Function(FilterMode mode) onFilterChanged;
  final void Function(double value) onVolumeChanged;
  final VoidCallback onVolumeChangeEnd;
  final void Function(double value) onSpeedChanged;
  final void Function(int index) onSelectDisc;
  final VoidCallback onExitPlayer;
  final bool isDualScreen;
  final DualScreenLayoutMode dualScreenLayout;
  final bool dualScreenSwapped;
  final double dualScreenPrimaryRatio;
  final bool dualScreenPrimaryOnRight;
  final bool dualLidClosed;
  final bool dualMicActive;
  final ValueChanged<DualScreenLayoutMode>? onDualScreenLayoutChanged;
  final VoidCallback? onDualScreenSwap;
  final ValueChanged<double>? onDualScreenRatioChanged;
  final VoidCallback? onDualScreenToggleSide;
  final VoidCallback? onDualScreenEditCustom;
  final VoidCallback? onDualScreenSavePerGame;
  final VoidCallback? onToggleDualLid;
  final ValueChanged<bool>? onDualMicBlowChanged;
  final bool showCloudSyncAction;
  final bool isCloudSyncing;
  final VoidCallback? onSyncCloudSave;
  final bool showPerformanceHud;
  final VoidCallback? onTogglePerformanceHud;
  final bool supportsInternalScale;
  final int currentInternalScale;
  final ValueChanged<int>? onInternalScaleChanged;

  const PlayerQuickMenu({
    super.key,
    required this.brand,
    required this.gameTitle,
    required this.isMobile,
    required this.menuFocusScope,
    required this.paused,
    required this.canSaveState,
    required this.busySlots,
    required this.slotSavedAt,
    required this.thumbVersion,
    required this.thumbPathForSlot,
    required this.showVirtualControls,
    required this.aspect,
    required this.filter,
    required this.volume,
    required this.speed,
    required this.discs,
    required this.activeDisc,
    required this.onClose,
    required this.onTogglePause,
    required this.onReset,
    required this.onShakeOrTouch,
    required this.onOpenAchievements,
    this.onOpenCoreOptions,
    this.onOpenCheats,
    this.onOpenPerGameSettings,
    required this.onEditTouchLayout,
    required this.onToggleVirtualControls,
    required this.onSaveSlot,
    required this.onLoadSlot,
    required this.onAspectChanged,
    required this.onFilterChanged,
    required this.onVolumeChanged,
    required this.onVolumeChangeEnd,
    required this.onSpeedChanged,
    required this.onSelectDisc,
    required this.onExitPlayer,
    this.isDualScreen = false,
    this.dualScreenLayout = DualScreenLayoutMode.hybridLandscape,
    this.dualScreenSwapped = false,
    this.dualScreenPrimaryRatio = 0.68,
    this.dualScreenPrimaryOnRight = false,
    this.dualLidClosed = false,
    this.dualMicActive = false,
    this.onDualScreenLayoutChanged,
    this.onDualScreenSwap,
    this.onDualScreenRatioChanged,
    this.onDualScreenToggleSide,
    this.onDualScreenEditCustom,
    this.onDualScreenSavePerGame,
    this.onToggleDualLid,
    this.onDualMicBlowChanged,
    this.showCloudSyncAction = false,
    this.isCloudSyncing = false,
    this.onSyncCloudSave,
    this.showPerformanceHud = false,
    this.onTogglePerformanceHud,
    this.supportsInternalScale = false,
    this.currentInternalScale = 1,
    this.onInternalScaleChanged,
  });

  @override
  State<PlayerQuickMenu> createState() => _PlayerQuickMenuState();
}

class _PlayerQuickMenuState extends State<PlayerQuickMenu> {
  _SideSection _openSection = _SideSection.none;

  void _toggle(_SideSection section) {
    setState(() {
      _openSection = _openSection == section ? _SideSection.none : section;
    });
  }

  Widget _menuRow({
    required IconData icon,
    required String label,
    String? trailing,
    VoidCallback? onTap,
    bool expanded = false,
    Color? color,
  }) {
    final fg = color ?? AppColors.text;
    return InkWell(
      onTap: onTap,
      borderRadius: Radii.smAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 17, color: color ?? AppColors.textMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            if (trailing != null)
              Text(
                trailing,
                style: AppTypography.mono.copyWith(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            if (expanded)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(
                  Icons.expand_less_rounded,
                  size: 16,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chipChoice<T>({
    required List<({T value, String label})> options,
    required T selected,
    required ValueChanged<T> onSelected,
  }) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final opt in options)
          ChoiceChip(
            label: Text(opt.label),
            selected: opt.value == selected,
            visualDensity: VisualDensity.compact,
            labelStyle: AppTypography.caption.copyWith(
              fontWeight: FontWeight.w600,
              color: opt.value == selected ? Colors.black : AppColors.text,
            ),
            selectedColor: AppColors.accent,
            backgroundColor: AppColors.surfaceAlt,
            side: BorderSide(
              color: opt.value == selected
                  ? AppColors.accent
                  : AppColors.borderSubtle,
            ),
            onSelected: (_) => onSelected(opt.value),
          ),
      ],
    );
  }

  Widget _buildSaveSlotRow(int slot) {
    final thumbPath = widget.thumbPathForSlot(slot);
    final hasThumb = !kIsWeb && File(thumbPath).existsSync();
    final isBusy = widget.busySlots.contains(slot);
    final enabled = widget.canSaveState && !isBusy;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt.withValues(alpha: 0.85),
          borderRadius: Radii.smAll,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Row(
          children: [
            Text(
              'Slot $slot',
              style: AppTypography.mono.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: hasThumb ? AppColors.accent : AppColors.textMuted,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                ),
                onPressed: enabled ? () => widget.onSaveSlot(slot) : null,
                child: Text(
                  'Salvar $slot',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                ),
                onPressed: enabled ? () => widget.onLoadSlot(slot) : null,
                child: Text(
                  'Carregar $slot',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;
    final panelWidth = isLandscape
        ? (size.width * 0.32).clamp(260.0, 340.0)
        : (size.width * 0.74).clamp(260.0, 320.0);
    final l10n = AppLocalizations.of(context);

    return Positioned.fill(
      child: FocusScope(
        node: widget.menuFocusScope,
        autofocus: true,
        child: Row(
          children: [
            // Translucent scrim on the left — game stays clearly visible; tap to close.
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onClose,
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.30),
                ),
              ),
            ),
            SafeArea(
              left: false,
              child: Container(
                key: const ValueKey('player-side-menu'),
                width: panelWidth,
                margin: const EdgeInsets.fromLTRB(0, 6, 6, 6),
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.93),
                  borderRadius: Radii.mdAll,
                  border: Border.all(
                    color: AppColors.border.withValues(alpha: 0.75),
                  ),
                ),
                child: Column(
                  children: [
                    // Compact Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Universal Emu • ${widget.brand.deviceName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.mono.copyWith(
                                    fontSize: 10.5,
                                    color: AppColors.accent,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.gameTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.title.copyWith(
                                    fontSize: 13.5,
                                    color: AppColors.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: widget.onClose,
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: AppColors.borderSubtle),
                    // Scrollable compact actions & inline submenus
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        children: [
                          _menuRow(
                            icon: Icons.play_arrow_rounded,
                            label: 'Continuar',
                            color: AppColors.accent,
                            onTap: widget.onClose,
                          ),
                          _menuRow(
                            icon: widget.paused
                                ? Icons.play_circle_outline_rounded
                                : Icons.pause_circle_outline_rounded,
                            label: widget.paused ? 'Retomar' : 'Pausar',
                            onTap: widget.onTogglePause,
                          ),
                          if (widget.canSaveState) ...[
                            _menuRow(
                              icon: Icons.save_outlined,
                              label: 'Salvar / Carregar estado',
                              expanded: _openSection == _SideSection.saveStates,
                              onTap: () => _toggle(_SideSection.saveStates),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Column(
                                children: [
                                  _buildSaveSlotRow(1),
                                  if (_openSection == _SideSection.saveStates) ...[
                                    _buildSaveSlotRow(2),
                                    _buildSaveSlotRow(3),
                                    _buildSaveSlotRow(4),
                                  ],
                                ],
                              ),
                            ),
                          ] else ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                              child: Text(
                                'Save states indisponíveis neste motor. O save interno do jogo continua funcionando normalmente.',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 11,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: _buildSaveSlotRow(1),
                            ),
                          ],
                          _menuRow(
                            icon: Icons.refresh_rounded,
                            label: 'Reiniciar',
                            onTap: widget.onReset,
                          ),
                          const Divider(height: 12, color: AppColors.borderSubtle),
                          // Toggle direto de 1 toque para o Painel de Desempenho (opcional)
                          if (widget.onTogglePerformanceHud != null)
                            InkWell(
                              onTap: widget.onTogglePerformanceHud,
                              borderRadius: Radii.smAll,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.speed_rounded,
                                      size: 17,
                                      color: AppColors.textMuted,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Painel de Desempenho',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.body.copyWith(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.text,
                                        ),
                                      ),
                                    ),
                                    Transform.scale(
                                      scale: 0.78,
                                      child: Switch.adaptive(
                                        value: widget.showPerformanceHud,
                                        onChanged: (_) =>
                                            widget.onTogglePerformanceHud!(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          // Desempenho inline submenu
                          _menuRow(
                            icon: Icons.bolt_rounded,
                            label: 'Desempenho',
                            trailing: widget.supportsInternalScale
                                ? '${widget.currentInternalScale}x'
                                : null,
                            expanded: _openSection == _SideSection.performance,
                            onTap: () => _toggle(_SideSection.performance),
                          ),
                          if (_openSection == _SideSection.performance)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (widget.supportsInternalScale &&
                                      widget.onInternalScaleChanged != null) ...[
                                    Text(
                                      'Resolução Interna 3D',
                                      style: AppTypography.caption.copyWith(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    _chipChoice<int>(
                                      selected: widget.currentInternalScale,
                                      options: const [
                                        (value: 1, label: '1x Nativo'),
                                        (value: 2, label: '2x HD'),
                                        (value: 3, label: '3x FHD'),
                                        (value: 4, label: '4x QHD'),
                                      ],
                                      onSelected: widget.onInternalScaleChanged!,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  if (widget.onTogglePerformanceHud != null)
                                    SwitchListTile.adaptive(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text(
                                        'Exibir FPS e Telemetria',
                                        style: TextStyle(fontSize: 12.5),
                                      ),
                                      value: widget.showPerformanceHud,
                                      onChanged: (_) =>
                                          widget.onTogglePerformanceHud!(),
                                    ),
                                ],
                              ),
                            ),
                          // Gráficos inline submenu
                          _menuRow(
                            icon: Icons.monitor_rounded,
                            label: 'Gráficos',
                            expanded: _openSection == _SideSection.graphics,
                            onTap: () => _toggle(_SideSection.graphics),
                          ),
                          if (_openSection == _SideSection.graphics)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Proporção',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _chipChoice<AspectMode>(
                                    selected: widget.aspect,
                                    options: const [
                                      (value: AspectMode.original, label: 'Original'),
                                      (value: AspectMode.widescreen, label: '16:9'),
                                      (value: AspectMode.pixelPerfect, label: 'Pixel'),
                                    ],
                                    onSelected: widget.onAspectChanged,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Filtro Visual',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _chipChoice<FilterMode>(
                                    selected: widget.filter,
                                    options: const [
                                      (value: FilterMode.crisp, label: 'Nítido'),
                                      (value: FilterMode.crtScanlines, label: 'CRT'),
                                      (value: FilterMode.lcdGrid, label: 'LCD'),
                                    ],
                                    onSelected: widget.onFilterChanged,
                                  ),
                                ],
                              ),
                            ),
                          // Áudio & Velocidade inline submenu
                          _menuRow(
                            icon: Icons.volume_up_rounded,
                            label: 'Áudio',
                            trailing: '${(widget.volume * 100).round()}%',
                            expanded: _openSection == _SideSection.audio,
                            onTap: () => _toggle(_SideSection.audio),
                          ),
                          if (_openSection == _SideSection.audio)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                              child: Slider(
                                value: widget.volume,
                                onChanged: widget.onVolumeChanged,
                                onChangeEnd: (_) => widget.onVolumeChangeEnd(),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Velocidade',
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _chipChoice<double>(
                                  selected: widget.speed,
                                  options: const [
                                    (value: 1.0, label: '1x'),
                                    (value: 2.0, label: '2x'),
                                    (value: 4.0, label: '4x'),
                                  ],
                                  onSelected: widget.onSpeedChanged,
                                ),
                              ],
                            ),
                          ),
                          // Controles inline submenu
                          if (widget.isMobile) ...[
                            _menuRow(
                              icon: Icons.sports_esports_rounded,
                              label: 'Controles',
                              expanded: _openSection == _SideSection.controls,
                              onTap: () => _toggle(_SideSection.controls),
                            ),
                            if (_openSection == _SideSection.controls)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: widget.onEditTouchLayout,
                                      icon: const Icon(Icons.tune_rounded, size: 15),
                                      label: const Text('Editar Layout'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: widget.onToggleVirtualControls,
                                      icon: Icon(
                                        widget.showVirtualControls
                                            ? Icons.visibility_off_rounded
                                            : Icons.visibility_rounded,
                                        size: 15,
                                      ),
                                      label: Text(
                                        widget.showVirtualControls
                                            ? 'Ocultar'
                                            : 'Mostrar',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          // Layout das telas (DS / 3DS)
                          if (widget.isDualScreen &&
                              widget.onDualScreenLayoutChanged != null) ...[
                            _menuRow(
                              icon: Icons.view_quilt_rounded,
                              label: 'Layout das telas',
                              expanded: _openSection == _SideSection.dualLayout,
                              onTap: () => _toggle(_SideSection.dualLayout),
                            ),
                            if (_openSection == _SideSection.dualLayout)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _chipChoice<DualScreenLayoutMode>(
                                      selected: widget.dualScreenLayout,
                                      options: const [
                                        (
                                          value: DualScreenLayoutMode.hybridLandscape,
                                          label: 'Principal Ampliada',
                                        ),
                                        (
                                          value: DualScreenLayoutMode.topBottom,
                                          label: 'Vertical',
                                        ),
                                        (
                                          value: DualScreenLayoutMode.sideBySide,
                                          label: 'Lado a Lado',
                                        ),
                                        (
                                          value: DualScreenLayoutMode.singleScreen,
                                          label: 'Tela Única',
                                        ),
                                        (
                                          value: DualScreenLayoutMode.custom,
                                          label: 'Livre',
                                        ),
                                      ],
                                      onSelected:
                                          widget.onDualScreenLayoutChanged!,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (widget.onDualScreenSwap != null)
                                          OutlinedButton.icon(
                                            onPressed: widget.onDualScreenSwap,
                                            icon: const Icon(
                                              Icons.swap_vert_rounded,
                                              size: 15,
                                            ),
                                            label: const Text('Trocar telas'),
                                          ),
                                        if (widget.onDualScreenToggleSide != null)
                                          OutlinedButton.icon(
                                            onPressed:
                                                widget.onDualScreenToggleSide,
                                            icon: const Icon(
                                              Icons.swap_horiz_rounded,
                                              size: 15,
                                            ),
                                            label: Text(
                                              widget.dualScreenPrimaryOnRight
                                                  ? 'Direita'
                                                  : 'Esquerda',
                                            ),
                                          ),
                                        if (widget.onToggleDualLid != null)
                                          OutlinedButton.icon(
                                            onPressed: widget.onToggleDualLid,
                                            icon: const Icon(
                                              Icons.menu_book_rounded,
                                              size: 15,
                                            ),
                                            label: Text(
                                              widget.dualLidClosed
                                                  ? 'Abrir Tampa'
                                                  : 'Fechar Tampa',
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          // Mais configurações
                          _menuRow(
                            icon: Icons.settings_outlined,
                            label: 'Configurações',
                            expanded: _openSection == _SideSection.more,
                            onTap: () => _toggle(_SideSection.more),
                          ),
                          if (_openSection == _SideSection.more)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (widget.onOpenCoreOptions != null)
                                    _menuRow(
                                      icon: Icons.memory_rounded,
                                      label: 'Opções do Motor',
                                      onTap: widget.onOpenCoreOptions,
                                    ),
                                  if (widget.onOpenCheats != null)
                                    _menuRow(
                                      icon: Icons.code_rounded,
                                      label: 'Cheats',
                                      onTap: widget.onOpenCheats,
                                    ),
                                  if (widget.onOpenPerGameSettings != null)
                                    _menuRow(
                                      icon: Icons.tune_rounded,
                                      label: 'Configurações deste Jogo',
                                      onTap: widget.onOpenPerGameSettings,
                                    ),
                                  if (widget.showCloudSyncAction &&
                                      widget.onSyncCloudSave != null)
                                    _menuRow(
                                      icon: Icons.cloud_upload_outlined,
                                      label: widget.isCloudSyncing
                                          ? 'Sincronizando...'
                                          : (l10n?.playerSyncCloudSave ??
                                              'Sincronizar Save na Nuvem'),
                                      onTap: widget.isCloudSyncing
                                          ? null
                                          : widget.onSyncCloudSave,
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: AppColors.borderSubtle),
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: _menuRow(
                        icon: Icons.power_settings_new_rounded,
                        label: 'Encerrar jogo',
                        color: AppColors.danger,
                        onTap: widget.onExitPlayer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
