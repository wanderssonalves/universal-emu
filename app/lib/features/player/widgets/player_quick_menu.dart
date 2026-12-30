import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../player_screen.dart';
import 'dual_screen_viewport.dart';

/// Slide-over quick menu for in-game controls, save states, video/audio options, and disc swap.
class PlayerQuickMenu extends StatelessWidget {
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
  final ValueChanged<DualScreenLayoutMode>? onDualScreenLayoutChanged;
  final VoidCallback? onDualScreenSwap;
  final ValueChanged<double>? onDualScreenRatioChanged;
  final VoidCallback? onDualScreenToggleSide;
  final VoidCallback? onDualScreenEditCustom;
  final VoidCallback? onDualScreenSavePerGame;
  final bool showCloudSyncAction;
  final bool isCloudSyncing;
  final VoidCallback? onSyncCloudSave;
  final bool showPerformanceHud;
  final VoidCallback? onTogglePerformanceHud;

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
    this.onDualScreenLayoutChanged,
    this.onDualScreenSwap,
    this.onDualScreenRatioChanged,
    this.onDualScreenToggleSide,
    this.onDualScreenEditCustom,
    this.onDualScreenSavePerGame,
    this.showCloudSyncAction = false,
    this.isCloudSyncing = false,
    this.onSyncCloudSave,
    this.showPerformanceHud = false,
    this.onTogglePerformanceHud,
  });

  String _formatSlotTimestamp(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Widget _buildSaveSlotCard(int slot) {
    final thumbPath = thumbPathForSlot(slot);
    final hasThumb = !kIsWeb && File(thumbPath).existsSync();
    final isBusy = busySlots.contains(slot);
    final savedAt = slotSavedAt[slot];
    final controlsEnabled = canSaveState && !isBusy;

    return Container(
      padding: const EdgeInsets.all(Spacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(
          color: (hasThumb || savedAt != null)
              ? AppColors.accent.withValues(alpha: 0.55)
              : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: Radii.xsAll,
            child: Container(
              width: 64,
              height: 48,
              color: AppColors.bg,
              alignment: Alignment.center,
              child: hasThumb
                  ? Image.file(
                      File(thumbPath),
                      key: ValueKey('$thumbPath-$thumbVersion'),
                      width: 64,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.photo_camera_outlined,
                        size: 20,
                        color: AppColors.textDisabled,
                      ),
                    )
                  : const Icon(
                      Icons.photo_camera_outlined,
                      size: 20,
                      color: AppColors.textDisabled,
                    ),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Slot $slot',
                      style: AppTypography.mono.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    if (savedAt != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        _formatSlotTimestamp(savedAt),
                        style: AppTypography.mono.copyWith(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          minimumSize: const Size(0, 28),
                          textStyle: const TextStyle(fontSize: 11),
                        ),
                        onPressed:
                            controlsEnabled ? () => onSaveSlot(slot) : null,
                        child: Text(isBusy ? '...' : 'Salvar $slot'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          minimumSize: const Size(0, 28),
                          textStyle: const TextStyle(fontSize: 11),
                        ),
                        onPressed:
                            controlsEnabled ? () => onLoadSlot(slot) : null,
                        child: Text('Carregar $slot'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      bottom: 0,
      right: 0,
      width: isMobile ? MediaQuery.sizeOf(context).width * 0.84 : 340,
      child: FocusScope(
        node: menuFocusScope,
        autofocus: true,
        child: Material(
          color: AppColors.surface.withValues(alpha: 0.97),
          elevation: 16,
          child: Container(
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(Spacing.lg),
                children: [
                  Row(
                    children: [
                      ConsoleLogo(brand: brand, size: 42),
                      const SizedBox(width: Spacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${brand.deviceCode} • ${brand.deviceName}',
                              style: AppTypography.label.copyWith(
                                color: brand.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              gameTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.title.copyWith(
                                fontSize: 15,
                                color: AppColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close,
                          color: AppColors.textMuted,
                        ),
                        onPressed: onClose,
                      ),
                    ],
                  ),
                  const Divider(
                    height: Spacing.xl,
                    color: AppColors.borderSubtle,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                          ),
                          onPressed: onTogglePause,
                          icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                          label: Text(paused ? 'Retomar' : 'Pausar'),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      OutlinedButton.icon(
                        onPressed: onReset,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Reset'),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onShakeOrTouch,
                      icon: const Icon(
                        Icons.vibration,
                        size: 18,
                        color: AppColors.accent,
                      ),
                      label: const Text('Agitar Controle (Shake) / Toque'),
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onOpenAchievements,
                      icon: const Icon(
                        Icons.emoji_events,
                        size: 18,
                        color: AppColors.accent,
                      ),
                      label: const Text('Conquistas RetroAchievements'),
                    ),
                  ),
                  if (onOpenCoreOptions != null) ...[
                    const SizedBox(height: Spacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: onOpenCoreOptions,
                        icon: const Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: AppColors.accent,
                        ),
                        label: const Text('Opções do Motor'),
                      ),
                    ),
                  ],
                  if (onOpenCheats != null) ...[
                    const SizedBox(height: Spacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: onOpenCheats,
                        icon: const Icon(
                          Icons.bolt_rounded,
                          size: 18,
                          color: AppColors.accent,
                        ),
                        label: const Text('Cheats'),
                      ),
                    ),
                  ],
                  if (onOpenPerGameSettings != null) ...[
                    const SizedBox(height: Spacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: onOpenPerGameSettings,
                        icon: const Icon(
                          Icons.settings_applications_outlined,
                          size: 18,
                          color: AppColors.accent,
                        ),
                        label: const Text('Configurações deste Jogo'),
                      ),
                    ),
                  ],
                  if (showCloudSyncAction && onSyncCloudSave != null) ...[
                    const SizedBox(height: Spacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const ValueKey<String>(
                          'player-quick-sync-cloud-btn',
                        ),
                        onPressed: isCloudSyncing ? null : onSyncCloudSave,
                        icon: isCloudSyncing
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.accent,
                                ),
                              )
                            : const Icon(
                                Icons.cloud_upload_outlined,
                                size: 18,
                                color: AppColors.accent,
                              ),
                        label: Text(
                          AppLocalizations.of(context)?.playerSyncCloudSave ??
                              'Sincronizar Save na Nuvem',
                        ),
                      ),
                    ),
                  ],
                  if (isMobile) ...[
                    const SizedBox(height: Spacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onEditTouchLayout,
                            icon: const Icon(
                              Icons.open_with,
                              size: 16,
                              color: AppColors.accent,
                            ),
                            label: const Text('Editar Layout'),
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        OutlinedButton.icon(
                          onPressed: onToggleVirtualControls,
                          icon: Icon(
                            showVirtualControls
                                ? Icons.visibility_off_outlined
                                : Icons.gamepad_outlined,
                            size: 16,
                          ),
                          label: Text(
                            showVirtualControls ? 'Ocultar' : 'Mostrar',
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Save States (Slots 1–4)',
                    style: AppTypography.title.copyWith(
                      fontSize: 13.5,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  if (!canSaveState) ...[
                    Container(
                      padding: const EdgeInsets.all(Spacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: Radii.smAll,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        'Save states indisponíveis neste motor. O save interno do jogo continua funcionando normalmente de forma separada.',
                        style: AppTypography.caption
                            .copyWith(color: AppColors.textMuted),
                      ),
                    ),
                    const SizedBox(height: Spacing.sm),
                  ],
                  for (int slot = 1; slot <= 4; slot++) ...[
                    _buildSaveSlotCard(slot),
                    if (slot < 4) const SizedBox(height: Spacing.sm),
                  ],
                  if (isDualScreen) ...[
                    const SizedBox(height: Spacing.lg),
                    Text(
                      'Telas DS / 3DS',
                      style: AppTypography.title.copyWith(
                        fontSize: 13.5,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: Spacing.sm),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in const <(DualScreenLayoutMode, String)>[
                          (DualScreenLayoutMode.hybridLandscape, 'Híbrido'),
                          (DualScreenLayoutMode.topBottom, 'Vertical'),
                          (DualScreenLayoutMode.sideBySide, 'Lado a Lado'),
                          (DualScreenLayoutMode.singleScreen, 'Tela Única'),
                          (DualScreenLayoutMode.custom, 'Livre'),
                        ])
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: dualScreenLayout == entry.$1,
                            onSelected: (_) =>
                                onDualScreenLayoutChanged?.call(entry.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: Spacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onDualScreenSwap,
                            icon: const Icon(Icons.swap_vert_rounded, size: 16),
                            label: Text(
                              dualScreenSwapped ? 'Invertido' : 'Trocar Telas',
                            ),
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onDualScreenToggleSide,
                            icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                            label: Text(
                              dualScreenPrimaryOnRight ? 'Direita' : 'Esquerda',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (dualScreenLayout ==
                        DualScreenLayoutMode.hybridLandscape) ...[
                      const SizedBox(height: Spacing.sm),
                      Text(
                        'Tela Principal (${(dualScreenPrimaryRatio * 100).round()}%)',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      Slider(
                        value: dualScreenPrimaryRatio.clamp(0.55, 0.80),
                        min: 0.55,
                        max: 0.80,
                        divisions: 25,
                        activeColor: AppColors.accent,
                        inactiveColor: AppColors.border,
                        onChanged: onDualScreenRatioChanged,
                      ),
                    ],
                    if (dualScreenLayout == DualScreenLayoutMode.custom &&
                        onDualScreenEditCustom != null) ...[
                      const SizedBox(height: Spacing.xs),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: onDualScreenEditCustom,
                          icon: const Icon(Icons.open_with_rounded, size: 16),
                          label: const Text('Editar Posição das Telas'),
                        ),
                      ),
                    ],
                    if (onDualScreenSavePerGame != null) ...[
                      const SizedBox(height: Spacing.xs),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: onDualScreenSavePerGame,
                          icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                          label: const Text('Salvar layout para este jogo'),
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: Spacing.lg),
                  if (onTogglePerformanceHud != null) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Painel de Desempenho',
                        style: AppTypography.title.copyWith(
                          fontSize: 13.5,
                          color: AppColors.text,
                        ),
                      ),
                      subtitle: Text(
                        'FPS, frametime, RAM e térmico na tela',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      value: showPerformanceHud,
                      activeTrackColor: brand.primary,
                      onChanged: (_) => onTogglePerformanceHud?.call(),
                    ),
                    const SizedBox(height: Spacing.sm),
                  ],
                  Text(
                    'Proporção da Tela',
                    style: AppTypography.title.copyWith(
                      fontSize: 13.5,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  SegmentedButton<AspectMode>(
                    segments: const [
                      ButtonSegment(
                        value: AspectMode.original,
                        label: Text('4:3'),
                      ),
                      ButtonSegment(
                        value: AspectMode.widescreen,
                        label: Text('16:9'),
                      ),
                      ButtonSegment(
                        value: AspectMode.pixelPerfect,
                        label: Text('Pixel'),
                      ),
                    ],
                    selected: {aspect},
                    onSelectionChanged: (s) => onAspectChanged(s.first),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Filtro Visual',
                    style: AppTypography.title.copyWith(
                      fontSize: 13.5,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  SegmentedButton<FilterMode>(
                    segments: const [
                      ButtonSegment(
                        value: FilterMode.crisp,
                        label: Text('Nítido'),
                      ),
                      ButtonSegment(
                        value: FilterMode.crtScanlines,
                        label: Text('CRT'),
                      ),
                      ButtonSegment(
                        value: FilterMode.lcdGrid,
                        label: Text('LCD'),
                      ),
                    ],
                    selected: {filter},
                    onSelectionChanged: (s) => onFilterChanged(s.first),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Volume (${(volume * 100).round()}%)',
                    style: AppTypography.title.copyWith(
                      fontSize: 13.5,
                      color: AppColors.text,
                    ),
                  ),
                  Slider(
                    value: volume,
                    activeColor: AppColors.accent,
                    inactiveColor: AppColors.border,
                    onChanged: onVolumeChanged,
                    onChangeEnd: (_) => onVolumeChangeEnd(),
                  ),
                  Text(
                    'Velocidade',
                    style: AppTypography.title.copyWith(
                      fontSize: 13.5,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  SegmentedButton<double>(
                    segments: const [
                      ButtonSegment(value: 1.0, label: Text('1x')),
                      ButtonSegment(value: 2.0, label: Text('2x')),
                      ButtonSegment(value: 4.0, label: Text('4x')),
                    ],
                    selected: {speed},
                    onSelectionChanged: (s) => onSpeedChanged(s.first),
                  ),
                  if (discs.length > 1) ...[
                    const SizedBox(height: Spacing.lg),
                    Text(
                      'Trocar Disco',
                      style: AppTypography.title.copyWith(
                        fontSize: 13.5,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: Spacing.sm),
                    Wrap(
                      spacing: Spacing.sm,
                      children: [
                        for (int i = 0; i < discs.length; i++)
                          ChoiceChip(
                            label: Text(discs[i]),
                            selected: activeDisc == i,
                            onSelected: (_) => onSelectDisc(i),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: Spacing.xl),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                    ),
                    onPressed: onExitPlayer,
                    icon: const Icon(Icons.exit_to_app),
                    label: const Text('Sair para Biblioteca'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
