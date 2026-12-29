import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../profile/player_profile.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'brand_mark.dart';
import 'cloud/cloud_status_sheet.dart';

part 'layout/desktop_sidebar.dart';
part 'layout/mobile_bottom_nav.dart';
part 'layout/quick_menu_overlay.dart';
part 'layout/top_bar.dart';

enum AppSection { home, library, engines, profile, settings }

class AppLayout extends StatefulWidget {
  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddGame;
  final VoidCallback? onOpenFilters;
  final bool isGridView;
  final VoidCallback? onToggleViewMode;
  final bool showTopbar;
  final bool showViewToggle;
  final bool controllerConnected;
  final String footerL1R1Label;
  final String? footerYLabel;
  final Color? ambientColor;
  final String? ambientCoverPath;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onOpenRetroAchievements;
  final bool quickMenuOpen;
  final VoidCallback? onToggleQuickMenu;
  final Widget child;

  const AppLayout({
    super.key,
    required this.activeSection,
    required this.onSelectSection,
    required this.searchController,
    required this.onSearchChanged,
    required this.onAddGame,
    this.onOpenFilters,
    this.isGridView = true,
    this.onToggleViewMode,
    this.showTopbar = true,
    this.showViewToggle = true,
    this.controllerConnected = true,
    this.footerL1R1Label = 'Alternar categoria',
    this.footerYLabel = 'Opções',
    this.ambientColor,
    this.ambientCoverPath,
    this.onToggleFullscreen,
    this.onOpenRetroAchievements,
    this.quickMenuOpen = false,
    this.onToggleQuickMenu,
    required this.child,
  });

  @override
  State<AppLayout> createState() => _AppLayoutState();
}

class _AppLayoutState extends State<AppLayout> {
  late Timer _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    super.dispose();
  }

  String get _clockText {
    final hh = _now.hour.toString().padLeft(2, '0');
    final mm = _now.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 760;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Fundo neutro quente com arte sutil do jogo em foco (leve, sem blur pesado).
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.surface, AppColors.bg],
              ),
            ),
          ),
          if (!kIsWeb &&
              widget.ambientCoverPath != null &&
              File(widget.ambientCoverPath!).existsSync())
            Positioned.fill(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 280),
                opacity: 0.14,
                child: Image.file(
                  File(widget.ambientCoverPath!),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                ),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.45, 1.0],
                  colors: [
                    AppColors.bg.withValues(alpha: 0.55),
                    AppColors.bg.withValues(alpha: 0.88),
                    AppColors.bg,
                  ],
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header adaptativo: Play Store no Mobile (< 760px) / Big Picture no Desktop
              if (isMobile)
                _PlayStoreMobileHeader(
                  searchController: widget.searchController,
                  onSearchChanged: widget.onSearchChanged,
                  onAddGame: widget.onAddGame,
                  onOpenProfile: () =>
                      widget.onSelectSection(AppSection.profile),
                )
              else
                _BigPictureHeader(
                  activeSection: widget.activeSection,
                  onSelectSection: widget.onSelectSection,
                  searchController: widget.searchController,
                  onSearchChanged: widget.onSearchChanged,
                  onAddGame: widget.onAddGame,
                  showSearch: widget.showTopbar,
                  showViewToggle: widget.showViewToggle,
                  isGridView: widget.isGridView,
                  onToggleViewMode: widget.onToggleViewMode,
                  controllerConnected: widget.controllerConnected,
                  clockText: _clockText,
                  onToggleFullscreen: widget.onToggleFullscreen,
                  onToggleQuickMenu: widget.onToggleQuickMenu,
                  onOpenRetroAchievements: widget.onOpenRetroAchievements,
                ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  switchInCurve: Motion.standard,
                  switchOutCurve: Motion.standard,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: child,
                  ),
                  child: KeyedSubtree(
                    key: ValueKey<AppSection>(widget.activeSection),
                    child: widget.child,
                  ),
                ),
              ),
              // Barra de navegação inferior no modo Mobile (largura < 760px)
              if (isMobile)
                _MobileBottomNav(
                  activeSection: widget.activeSection,
                  onSelectSection: widget.onSelectSection,
                ),
            ],
          ),
          // Steam Guide Quick Menu Overlay
          if (widget.quickMenuOpen)
            _BigPictureQuickMenu(
              activeSection: widget.activeSection,
              onClose: () => widget.onToggleQuickMenu?.call(),
              onSelectSection: (s) {
                widget.onToggleQuickMenu?.call();
                widget.onSelectSection(s);
              },
              onAddGame: () {
                widget.onToggleQuickMenu?.call();
                widget.onAddGame();
              },
              onOpenRetroAchievements: () {
                widget.onToggleQuickMenu?.call();
                widget.onOpenRetroAchievements?.call();
              },
              onToggleFullscreen: () {
                widget.onToggleQuickMenu?.call();
                widget.onToggleFullscreen?.call();
              },
            ),
        ],
      ),
    );
  }
}

class ControllerFooter extends StatelessWidget {
  final String l1R1Label;
  final String? yLabel;
  final bool controllerConnected;

  const ControllerFooter({
    super.key,
    required this.l1R1Label,
    this.yLabel = 'Opções',
    this.controllerConnected = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(
          top: BorderSide(color: AppColors.borderSubtle),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _bumperPill('L1 / R1'),
            const SizedBox(width: Spacing.sm),
            _label(l1R1Label),
            const SizedBox(width: Spacing.xl),
            _bumperPill('LT / RT'),
            const SizedBox(width: Spacing.sm),
            _label('Alternar abas'),
            const SizedBox(width: Spacing.xl),
            _actionDot('A', AppColors.success),
            const SizedBox(width: Spacing.sm),
            _label('Jogar / Confirmar'),
            const SizedBox(width: Spacing.xl),
            _actionDot('B', AppColors.danger),
            const SizedBox(width: Spacing.sm),
            _label('Voltar'),
            if (yLabel != null) ...[
              const SizedBox(width: Spacing.xl),
              _actionDot('Y', AppColors.warning),
              const SizedBox(width: Spacing.sm),
              _label(yLabel!),
            ],
            const SizedBox(width: Spacing.xl),
            _bumperPill('START'),
            const SizedBox(width: Spacing.sm),
            _label(controllerConnected
                ? 'Menu do app'
                : 'Menu / F11 Tela cheia'),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: AppTypography.mono.copyWith(
        fontSize: 10.5,
        color: AppColors.textMuted,
      ),
    );
  }

  Widget _bumperPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.xsAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: AppTypography.mono.copyWith(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppColors.text,
        ),
      ),
    );
  }

  Widget _actionDot(String letter, Color color) {
    return Container(
      width: 17,
      height: 17,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color.withValues(alpha: 0.8), width: 1.2),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: AppTypography.mono.copyWith(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
