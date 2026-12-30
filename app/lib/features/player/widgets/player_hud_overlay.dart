import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../settings/widgets/log_viewer_dialog.dart';
import 'performance_hud.dart';

/// Isolated HUD compositing layer for [PlayerScreen], grouping top quick bars,
/// speed badge, RetroAchievements unlock banner, and status toasts into a
/// single [Stack] so its [RepaintBoundary] never forces video or touch repaints.
class PlayerHudOverlay extends StatelessWidget {
  final ConsoleBrand brand;
  final bool isMobile;
  final bool showDualQuickBar;
  final bool dualSwapped;
  final bool dualPrimaryOnRight;
  final bool dualLidClosed;
  final bool dualMicActive;
  final VoidCallback? onSwapDualScreens;
  final VoidCallback? onCycleDualLayout;
  final VoidCallback? onToggleDualPrimarySide;
  final ValueChanged<bool>? onDualMicBlowChanged;
  final VoidCallback? onToggleDualLid;
  final bool showMobileQuickBar;
  final bool mobileQuickBarExpanded;
  final bool canSaveState;
  final double speed;
  final VoidCallback onExpandMobileQuickBar;
  final VoidCallback onCollapseMobileQuickBar;
  final VoidCallback onQuickSave;
  final VoidCallback onQuickLoad;
  final VoidCallback onToggleSpeed;
  final VoidCallback onEditLayout;
  final VoidCallback onOpenMenu;
  final VoidCallback onExit;
  final Map<String, dynamic>? raBanner;
  final String? toastMessage;
  final bool showPerformanceHud;
  final String coreId;
  final String backendLabel;
  final int frameWidth;
  final int frameHeight;
  final double fps;
  final double frametimeMs;
  final int droppedFrames;
  final PlayerPerfTelemetry? perfTelemetry;
  final VoidCallback? onPerfSnapshotCopied;

  const PlayerHudOverlay({
    super.key,
    required this.brand,
    required this.isMobile,
    required this.showDualQuickBar,
    required this.dualSwapped,
    required this.dualPrimaryOnRight,
    required this.dualLidClosed,
    required this.dualMicActive,
    this.onSwapDualScreens,
    this.onCycleDualLayout,
    this.onToggleDualPrimarySide,
    this.onDualMicBlowChanged,
    this.onToggleDualLid,
    required this.showMobileQuickBar,
    required this.mobileQuickBarExpanded,
    required this.canSaveState,
    required this.speed,
    required this.onExpandMobileQuickBar,
    required this.onCollapseMobileQuickBar,
    required this.onQuickSave,
    required this.onQuickLoad,
    required this.onToggleSpeed,
    required this.onEditLayout,
    required this.onOpenMenu,
    required this.onExit,
    this.raBanner,
    this.toastMessage,
    this.showPerformanceHud = false,
    this.coreId = '',
    this.backendLabel = '',
    this.frameWidth = 0,
    this.frameHeight = 0,
    this.fps = 0.0,
    this.frametimeMs = 0.0,
    this.droppedFrames = 0,
    this.perfTelemetry,
    this.onPerfSnapshotCopied,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (showDualQuickBar &&
            onSwapDualScreens != null &&
            onCycleDualLayout != null &&
            onToggleDualPrimarySide != null &&
            onDualMicBlowChanged != null &&
            onToggleDualLid != null)
          DualScreenQuickBar(
            brand: brand,
            isMobile: isMobile,
            swapped: dualSwapped,
            primaryOnRight: dualPrimaryOnRight,
            lidClosed: dualLidClosed,
            micActive: dualMicActive,
            onSwapScreens: onSwapDualScreens!,
            onCycleLayout: onCycleDualLayout!,
            onTogglePrimarySide: onToggleDualPrimarySide!,
            onMicBlowChanged: onDualMicBlowChanged!,
            onToggleLid: onToggleDualLid!,
          ),
        if (showMobileQuickBar)
          PlayerMobileQuickBar(
            brand: brand,
            expanded: mobileQuickBarExpanded,
            canSaveState: canSaveState,
            speed: speed,
            onExpand: onExpandMobileQuickBar,
            onCollapse: onCollapseMobileQuickBar,
            onQuickSave: onQuickSave,
            onQuickLoad: onQuickLoad,
            onToggleSpeed: onToggleSpeed,
            onEditLayout: onEditLayout,
            onOpenMenu: onOpenMenu,
            onExit: onExit,
          ),
        if (speed > 1.0)
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: IgnorePointer(
                child: Container(
                  key: const ValueKey('player-speed-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.scrim.withValues(alpha: 0.68),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: brand.primary.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.fast_forward_rounded,
                        size: 13,
                        color: brand.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        speed == speed.roundToDouble()
                            ? '${speed.toInt()}x'
                            : '${speed.toStringAsFixed(1)}x',
                        style: AppTypography.mono.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (raBanner != null) PlayerAchievementBanner(banner: raBanner!),
        if (showPerformanceHud)
          PerformanceHudOverlay(
            coreId: coreId,
            backendLabel: backendLabel,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            speed: speed,
            fps: fps,
            frametimeMs: frametimeMs,
            frametimeP95Ms: perfTelemetry?.frametimeP95Ms ?? 0.0,
            emulationSpeedPercent: perfTelemetry?.emulationSpeedPercent ?? 100.0,
            droppedFrames: droppedFrames,
            audioUnderruns: perfTelemetry?.audioUnderruns ?? 0,
            profileLabel: perfTelemetry?.profileLabel ?? 'Automático',
            tierLabel: perfTelemetry?.tierLabel ?? '',
            lastAdaptiveAction: perfTelemetry?.lastAdaptiveAction,
            onExportSnapshot: onPerfSnapshotCopied,
          ),
        if (toastMessage != null) PlayerToastBanner(brand: brand, message: toastMessage!),
      ],
    );
  }
}

/// Top floating mobile quick-action pill and expandable toolbar.
class PlayerMobileQuickBar extends StatelessWidget {
  final ConsoleBrand brand;
  final bool expanded;
  final bool canSaveState;
  final double speed;
  final VoidCallback onExpand;
  final VoidCallback onCollapse;
  final VoidCallback onQuickSave;
  final VoidCallback onQuickLoad;
  final VoidCallback onToggleSpeed;
  final VoidCallback onEditLayout;
  final VoidCallback onOpenMenu;
  final VoidCallback onExit;

  const PlayerMobileQuickBar({
    super.key,
    required this.brand,
    required this.expanded,
    required this.canSaveState,
    required this.speed,
    required this.onExpand,
    required this.onCollapse,
    required this.onQuickSave,
    required this.onQuickLoad,
    required this.onToggleSpeed,
    required this.onEditLayout,
    required this.onOpenMenu,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 6,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: !expanded
                ? GestureDetector(
                    key: const ValueKey('quick-menu-pill'),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onExpand();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.scrim.withValues(alpha: 0.62),
                        borderRadius: Radii.lgAll,
                        border: Border.all(
                          color: brand.primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            size: 14,
                            color: AppColors.text.withValues(alpha: 0.85),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Menu',
                            style: AppTypography.mono.copyWith(
                              fontSize: 10.5,
                              color: AppColors.text.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Material(
                    key: const ValueKey('quick-menu-bar'),
                    color: AppColors.surface.withValues(alpha: 0.94),
                    borderRadius: Radii.lgAll,
                    elevation: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: Radii.lgAll,
                        border: Border.all(
                          color: brand.primary.withValues(alpha: 0.65),
                        ),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _QuickActionIcon(
                              icon: Icons.save_outlined,
                              label: 'Salvar',
                              onTap: canSaveState ? onQuickSave : null,
                            ),
                            _QuickActionIcon(
                              icon: Icons.restore_outlined,
                              label: 'Carregar',
                              onTap: canSaveState ? onQuickLoad : null,
                            ),
                            _QuickActionIcon(
                              icon: Icons.fast_forward_rounded,
                              label: speed > 1.0 ? '${speed.toInt()}x' : '2x',
                              active: speed > 1.0,
                              onTap: onToggleSpeed,
                            ),
                            _QuickActionIcon(
                              icon: Icons.open_with_rounded,
                              label: 'Layout',
                              onTap: onEditLayout,
                            ),
                            _QuickActionIcon(
                              icon: Icons.menu_rounded,
                              label: 'Opções',
                              onTap: onOpenMenu,
                            ),
                            _QuickActionIcon(
                              icon: Icons.exit_to_app_rounded,
                              label: 'Sair',
                              danger: true,
                              onTap: onExit,
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              iconSize: 16,
                              onPressed: onCollapse,
                              icon: const Icon(
                                Icons.close,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _QuickActionIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool danger;

  const _QuickActionIcon({
    required this.icon,
    required this.label,
    this.onTap,
    this.active = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.danger
        : active
            ? AppColors.accent
            : (onTap == null ? AppColors.textDisabled : AppColors.text);
    return InkWell(
      borderRadius: Radii.smAll,
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              onTap!();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: AppTypography.mono.copyWith(
                fontSize: 9.5,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact translucent top quick bar for Dual-Screen systems (Nintendo DS / 3DS).
///
/// Provides instant 0ms controls for Screen Swap, Layout Cycling, Flip Side,
/// Hold-to-Blow Microphone, and Lid (Hinge) toggle.
class DualScreenQuickBar extends StatelessWidget {
  final ConsoleBrand brand;
  final bool isMobile;
  final bool swapped;
  final bool primaryOnRight;
  final bool lidClosed;
  final bool micActive;
  final VoidCallback onSwapScreens;
  final VoidCallback onCycleLayout;
  final VoidCallback onTogglePrimarySide;
  final ValueChanged<bool> onMicBlowChanged;
  final VoidCallback onToggleLid;

  const DualScreenQuickBar({
    super.key,
    required this.brand,
    required this.isMobile,
    required this.swapped,
    required this.primaryOnRight,
    required this.lidClosed,
    required this.micActive,
    required this.onSwapScreens,
    required this.onCycleLayout,
    required this.onTogglePrimarySide,
    required this.onMicBlowChanged,
    required this.onToggleLid,
  });

  Widget _pillButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    final color = active ? brand.primary : AppColors.text.withValues(alpha: 0.88);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        borderRadius: Radii.smAll,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          child: Icon(icon, size: 15, color: color),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 6,
      left: isMobile ? 8 : 0,
      right: isMobile ? null : 0,
      child: SafeArea(
        child: Align(
          alignment: isMobile ? Alignment.topLeft : Alignment.topCenter,
          child: Material(
            key: const ValueKey('dual-screen-quick-bar'),
            color: AppColors.scrim.withValues(alpha: 0.56),
            borderRadius: Radii.lgAll,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: Radii.lgAll,
                border: Border.all(
                  color: brand.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _pillButton(
                    key: const ValueKey('ds-quick-swap'),
                    icon: Icons.swap_vert_rounded,
                    tooltip: 'Trocar Telas (Tab / R3)',
                    active: swapped,
                    onTap: onSwapScreens,
                  ),
                  _pillButton(
                    key: const ValueKey('ds-quick-layout'),
                    icon: Icons.view_quilt_rounded,
                    tooltip: 'Alternar Layout',
                    onTap: onCycleLayout,
                  ),
                  _pillButton(
                    key: const ValueKey('ds-quick-flip'),
                    icon: Icons.swap_horiz_rounded,
                    tooltip: 'Inverter Lado (Esq/Dir)',
                    active: primaryOnRight,
                    onTap: onTogglePrimarySide,
                  ),
                  Tooltip(
                    message: 'Microfone (Segurar)',
                    child: Listener(
                      key: const ValueKey('ds-quick-mic'),
                      onPointerDown: (_) {
                        HapticFeedback.lightImpact();
                        onMicBlowChanged(true);
                      },
                      onPointerUp: (_) => onMicBlowChanged(false),
                      onPointerCancel: (_) => onMicBlowChanged(false),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 5,
                        ),
                        child: Icon(
                          micActive ? Icons.mic_rounded : Icons.mic_none_rounded,
                          size: 15,
                          color: micActive
                              ? brand.primary
                              : AppColors.text.withValues(alpha: 0.88),
                        ),
                      ),
                    ),
                  ),
                  _pillButton(
                    key: const ValueKey('ds-quick-lid'),
                    icon: lidClosed
                        ? Icons.menu_book_rounded
                        : Icons.auto_stories_outlined,
                    tooltip: lidClosed ? 'Abrir Tampa' : 'Fechar Tampa',
                    active: lidClosed,
                    onTap: onToggleLid,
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

/// Animated RetroAchievements unlock banner displayed at top-right.
class PlayerAchievementBanner extends StatelessWidget {
  final Map<String, dynamic> banner;

  const PlayerAchievementBanner({super.key, required this.banner});

  @override
  Widget build(BuildContext context) {
    final pts = (banner['points'] as int?) ?? 0;
    final xp = (banner['xp'] as int?) ?? 0;
    final trophyColor = pts >= 50
        ? const Color(0xFFFFD54F) // Ouro
        : (pts >= 10
            ? const Color(0xFFD0D7DE) // Prata
            : const Color(0xFFCD7F52)); // Bronze

    return Positioned(
      top: 22,
      right: 22,
      child: SafeArea(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(banner),
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => Transform.translate(
            offset: Offset((1.0 - t) * 48, 0),
            child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
          ),
          child: Container(
            constraints: const BoxConstraints(minWidth: 310, maxWidth: 380),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1B1F).withValues(alpha: 0.93),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: 1,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x88000000),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: trophyColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(
                    Icons.emoji_events_rounded,
                    color: trophyColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            size: 15,
                            color: trophyColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              (banner['title'] as String?) ?? 'Conquista',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.title.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFF5F6F8),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        xp > 0
                            ? 'Conquista desbloqueada! • +$xp XP'
                            : 'Conquista desbloqueada!',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          fontSize: 12,
                          color: const Color(0xFFA0A4AE),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom-right status toast with console logo.
class PlayerToastBanner extends StatelessWidget {
  final ConsoleBrand brand;
  final String message;

  const PlayerToastBanner({
    super.key,
    required this.brand,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: Spacing.xl,
      right: Spacing.xl,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: Radii.mdAll,
          border: Border.all(color: AppColors.accent),
          boxShadow: Elevation.level2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConsoleLogo(brand: brand, size: 20),
            const SizedBox(width: Spacing.sm),
            Text(
              message,
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder shown in the game viewport before the first framebuffer arrives.
class PlayerViewportPlaceholder extends StatelessWidget {
  final ConsoleBrand brand;
  final String gameTitle;
  final bool emulationStarted;
  final String? statusMessage;

  const PlayerViewportPlaceholder({
    super.key,
    required this.brand,
    required this.gameTitle,
    required this.emulationStarted,
    this.statusMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConsoleLogo(brand: brand, size: 72, showCode: true),
            const SizedBox(height: Spacing.md),
            Text(
              brand.deviceName,
              style: AppTypography.h3.copyWith(
                color: AppColors.text,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              gameTitle,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMuted,
            ),
            const SizedBox(height: Spacing.md),
            if (emulationStarted) ...[
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(height: Spacing.sm),
            ],
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.md,
                vertical: Spacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: Radii.smAll,
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                emulationStarted
                    ? 'Carregando jogo e compilando shaders...'
                    : (statusMessage ??
                        'Pressione ESC ou clique para abrir o menu rápido'),
                textAlign: TextAlign.center,
                style:
                    AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
            ),
            if (!emulationStarted &&
                statusMessage != null &&
                !statusMessage!.startsWith('Iniciando') &&
                !statusMessage!.startsWith('Modo Preview')) ...[
              const SizedBox(height: Spacing.md),
              OutlinedButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const LogViewerDialog(),
                ),
                icon: const Icon(Icons.article_outlined, size: 16),
                label: const Text('Ver Logs'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// RetroAchievements modal listing unlocked and locked achievements for the active ROM.
class PlayerAchievementsDialog extends StatelessWidget {
  final Map<String, dynamic>? summary;
  final bool raConnected;

  const PlayerAchievementsDialog({
    super.key,
    required this.summary,
    required this.raConnected,
  });

  @override
  Widget build(BuildContext context) {
    final achs = ((summary?['achievements'] as List<dynamic>?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.mdAll,
        side: const BorderSide(color: AppColors.border),
      ),
      title: Row(
        children: [
          const Icon(Icons.emoji_events, color: AppColors.accent),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              summary != null
                  ? '${summary!['title']} (${summary!['unlockedAchievements']}/${summary!['totalAchievements']})'
                  : 'Conquistas RetroAchievements',
              style: AppTypography.title.copyWith(color: AppColors.text),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        height: 360,
        child: summary == null
            ? Center(
                child: Text(
                  raConnected
                      ? 'Nenhuma conquista encontrada para esta ROM no RetroAchievements.'
                      : 'Conecte sua conta RetroAchievements em Ajustes.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMuted,
                ),
              )
            : ListView.separated(
                itemCount: achs.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 10,
                  color: AppColors.borderSubtle,
                ),
                itemBuilder: (_, i) {
                  final a = achs[i];
                  final unlocked = (a['unlocked'] as bool?) ?? false;
                  final pts = (a['points'] as int?) ?? 0;
                  return Row(
                    children: [
                      Icon(
                        unlocked ? Icons.emoji_events : Icons.lock_outline,
                        color: unlocked
                            ? AppColors.accent
                            : AppColors.textDisabled,
                        size: 22,
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (a['title'] as String?) ?? '',
                              style: AppTypography.title.copyWith(
                                fontSize: 13.5,
                                color: unlocked ? AppColors.text : AppColors.textMuted,
                              ),
                            ),
                            Text(
                              (a['description'] as String?) ?? '',
                              style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '$pts pts',
                        style: AppTypography.mono.copyWith(
                          fontWeight: FontWeight.w700,
                          color: unlocked ? AppColors.success : AppColors.textDisabled,
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar')),
      ],
    );
  }
}

/// CRT horizontal scanline overlay painter.
class PlayerScanlinePainter extends CustomPainter {
  const PlayerScanlinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.28);
    for (double y = 0; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Handheld LCD pixel grid overlay painter.
class PlayerLcdGridPainter extends CustomPainter {
  const PlayerLcdGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.18);
    for (double y = 0; y < size.height; y += 5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    for (double x = 0; x < size.width; x += 5) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
