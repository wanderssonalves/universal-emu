import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../profile/player_profile.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'brand_mark.dart';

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
              if (MediaQuery.sizeOf(context).width < 760)
                _PlayStoreMobileHeader(
                  searchController: widget.searchController,
                  onSearchChanged: widget.onSearchChanged,
                  onAddGame: widget.onAddGame,
                  onOpenProfile: () => widget.onSelectSection(AppSection.profile),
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
              if (MediaQuery.sizeOf(context).width < 760)
                NavigationBar(
                  height: 62,
                  backgroundColor: AppColors.sidebar,
                  indicatorColor: AppColors.accentSoft,
                  selectedIndex: switch (widget.activeSection) {
                    AppSection.home => 0,
                    AppSection.library => 1,
                    AppSection.engines => 2,
                    _ => 3,
                  },
                  onDestinationSelected: (idx) {
                    final target = switch (idx) {
                      0 => AppSection.home,
                      1 => AppSection.library,
                      2 => AppSection.engines,
                      _ => AppSection.settings,
                    };
                    widget.onSelectSection(target);
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded, color: AppColors.accent),
                      label: 'Início',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.grid_view_outlined),
                      selectedIcon: Icon(Icons.grid_view_rounded, color: AppColors.accent),
                      label: 'Biblioteca',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.layers_outlined),
                      selectedIcon: Icon(Icons.layers_rounded, color: AppColors.accent),
                      label: 'Motores',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings_rounded, color: AppColors.accent),
                      label: 'Ajustes',
                    ),
                  ],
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

class _PlayStoreMobileHeader extends StatelessWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddGame;
  final VoidCallback onOpenProfile;

  const _PlayStoreMobileHeader({
    required this.searchController,
    required this.onSearchChanged,
    required this.onAddGame,
    required this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: Radii.pillAll,
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const BrandMark(size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: searchController,
                        onChanged: onSearchChanged,
                        style: AppTypography.body.copyWith(fontSize: 14),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: 'Buscar jogos ou consoles...',
                          hintStyle: AppTypography.body.copyWith(
                            fontSize: 14,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                    const Icon(Icons.search_rounded, size: 20, color: AppColors.textMuted),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: AppColors.accent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onAddGame,
                child: const SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(Icons.add_rounded, color: AppColors.onAccent, size: 22),
                ),
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              customBorder: const CircleBorder(),
              onTap: onOpenProfile,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(Icons.person_rounded, size: 20, color: AppColors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigPictureHeader extends StatelessWidget {
  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddGame;
  final bool showSearch;
  final bool showViewToggle;
  final bool isGridView;
  final VoidCallback? onToggleViewMode;
  final bool controllerConnected;
  final String clockText;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onToggleQuickMenu;
  final VoidCallback? onOpenRetroAchievements;

  const _BigPictureHeader({
    required this.activeSection,
    required this.onSelectSection,
    required this.searchController,
    required this.onSearchChanged,
    required this.onAddGame,
    required this.showSearch,
    required this.showViewToggle,
    required this.isGridView,
    required this.onToggleViewMode,
    required this.controllerConnected,
    required this.clockText,
    required this.onToggleFullscreen,
    required this.onToggleQuickMenu,
    required this.onOpenRetroAchievements,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 1360;
    final dense = width < 1240;

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      decoration: BoxDecoration(
        color: AppColors.bg.withValues(alpha: 0.78),
        border: const Border(
          bottom: BorderSide(color: AppColors.borderSubtle),
        ),
      ),
      child: Row(
        children: [
          _MenuButton(onTap: onToggleQuickMenu, compact: compact),

          const Spacer(),

          // Busca compacta + Adicionar
          if (showSearch) ...[
            SizedBox(
              width: dense ? 200 : 250,
              child: _SearchField(
                controller: searchController,
                onChanged: onSearchChanged,
              ),
            ),
            const SizedBox(width: Spacing.xs),
            _IconSquareButton(
              tooltip: 'Adicionar jogo',
              icon: Icons.add_rounded,
              onPressed: onAddGame,
            ),
            if (showViewToggle) ...[
              const SizedBox(width: Spacing.xs),
              _IconSquareButton(
                tooltip: isGridView ? 'Lista' : 'Grade',
                icon: isGridView
                    ? Icons.grid_view_rounded
                    : Icons.view_list_rounded,
                onPressed: onToggleViewMode,
              ),
            ],
            const SizedBox(width: Spacing.sm),
          ],

          // Status Icons (Controller, Fullscreen, Clock)
          _ControllerChip(connected: controllerConnected),

          if (onToggleFullscreen != null) ...[
            const SizedBox(width: Spacing.xs),
            _IconSquareButton(
              tooltip: 'Tela Cheia (F11)',
              icon: Icons.fullscreen_rounded,
              onPressed: onToggleFullscreen,
            ),
          ],

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
            child: Text(
              clockText,
              style: AppTypography.mono.copyWith(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),

          // Avatar limpo de Perfil (sem texto longo)
          ListenableBuilder(
            listenable: PlayerProfileStore.instance,
            builder: (context, _) {
              final profile = PlayerProfileStore.instance;
              final lp = profile.levelProgress;
              final initial = profile.displayName.trim().isEmpty
                  ? '?'
                  : profile.displayName.trim()[0].toUpperCase();
              final hasLocalAvatar = !kIsWeb &&
                  profile.avatarPath != null &&
                  File(profile.avatarPath!).existsSync();
              return Tooltip(
                message: '${profile.displayName} • Nível ${lp.level}',
                child: InkWell(
                  borderRadius: Radii.smAll,
                  onTap: () => onSelectSection(AppSection.profile),
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: Radii.smAll,
                      border: Border.all(
                        color: activeSection == AppSection.profile
                            ? AppColors.accent
                            : AppColors.border,
                        width: activeSection == AppSection.profile ? 1.8 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: hasLocalAvatar
                        ? Image.file(
                            File(profile.avatarPath!),
                            width: 32,
                            height: 32,
                            fit: BoxFit.cover,
                          )
                        : (profile.raAvatarUrl != null &&
                                profile.raAvatarUrl!.isNotEmpty
                            ? Image.network(
                                profile.raAvatarUrl!,
                                width: 32,
                                height: 32,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Text(
                                  initial,
                                  style: AppTypography.h3.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.accent,
                                  ),
                                ),
                              )
                            : Text(
                                initial,
                                style: AppTypography.h3.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accent,
                                ),
                              )),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HeaderNavPill extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  const _HeaderNavPill({
    required this.icon,
    required this.label,
    required this.selected,
    this.showLabel = true,
    required this.onTap,
  });

  @override
  State<_HeaderNavPill> createState() => _HeaderNavPillState();
}

class _HeaderNavPillState extends State<_HeaderNavPill> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Motion.medium,
            curve: Motion.standard,
            padding: EdgeInsets.symmetric(
              horizontal: widget.showLabel ? 12 : 9,
              vertical: 7,
            ),
            decoration: BoxDecoration(
              color: widget.selected
                  ? AppColors.accentSoft
                  : (_hovered ? AppColors.surfaceAlt : Colors.transparent),
              borderRadius: Radii.smAll,
              border: Border.all(
                color: _focused
                    ? AppColors.accent
                    : (widget.selected
                        ? AppColors.accent.withValues(alpha: 0.55)
                        : (_hovered ? AppColors.border : Colors.transparent)),
                width: _focused ? 2 : 1,
              ),
              boxShadow: _focused ? AppTheme.focusRing() : null,
            ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 15,
                color: widget.selected ? AppColors.accent : AppColors.textSecondary,
              ),
              if (widget.showLabel) ...[
                const SizedBox(width: 7),
                Text(
                  widget.label,
                  style: AppTypography.title.copyWith(
                    fontSize: 12.5,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
                    color:
                        widget.selected ? AppColors.accent : AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// Botão da marca que abre o menu lateral (equivalente ao botão Guide).
class _MenuButton extends StatefulWidget {
  final VoidCallback? onTap;
  final bool compact;

  const _MenuButton({required this.onTap, required this.compact});

  @override
  State<_MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<_MenuButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Motion.medium,
            curve: Motion.standard,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: _hovered ? AppColors.surfaceAlt : AppColors.surface,
              borderRadius: Radii.smAll,
              border: Border.all(
                color: _focused
                    ? AppColors.accent
                    : (_hovered ? AppColors.border : AppColors.borderSubtle),
                width: _focused ? 2 : 1,
              ),
              boxShadow: _focused ? Elevation.focusRing(AppColors.accent) : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(size: 24, mono: true),
                if (!widget.compact) ...[
                  const SizedBox(width: 8),
                  Text(
                    'MENU',
                    style: AppTypography.label.copyWith(
                      fontSize: 10,
                      letterSpacing: 1.6,
                      color: _hovered ? AppColors.text : AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Campo de busca com anel de foco do acento (sem pílula de vidro).
class _SearchField extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchField({required this.controller, required this.onChanged});

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.medium,
      curve: Motion.standard,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: Radii.smAll,
        border: Border.all(
          color: _focused ? AppColors.accent : AppColors.border,
        ),
        boxShadow: _focused ? Elevation.focusRing(AppColors.accent) : null,
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        onChanged: widget.onChanged,
        style: AppTypography.body.copyWith(fontSize: 13, color: AppColors.text),
        cursorColor: AppColors.accent,
        decoration: InputDecoration(
          hintText: 'Buscar jogos ou consoles...',
          hintStyle: AppTypography.body.copyWith(
            color: AppColors.textDisabled,
            fontSize: 12.5,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.textMuted,
            size: 17,
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 36),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 9),
        ),
      ),
    );
  }
}

/// Botão quadrado de ícone (view toggle, fullscreen).
class _IconSquareButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  const _IconSquareButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  State<_IconSquareButton> createState() => _IconSquareButtonState();
}

class _IconSquareButtonState extends State<_IconSquareButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: FocusableActionDetector(
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: Motion.fast,
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _hovered ? AppColors.surfaceAlt : Colors.transparent,
                borderRadius: Radii.smAll,
                border: Border.all(
                  color: _focused
                      ? AppColors.accent
                      : (_hovered ? AppColors.border : Colors.transparent),
                ),
              ),
              child: Icon(
                widget.icon,
                size: 18,
                color: _hovered || _focused
                    ? AppColors.text
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indicador de controle conectado / modo teclado.
class _ControllerChip extends StatelessWidget {
  final bool connected;

  const _ControllerChip({required this.connected});

  @override
  Widget build(BuildContext context) {
    final color = connected ? AppColors.success : AppColors.textMuted;
    return Tooltip(
      message: connected ? 'Controle conectado' : 'Modo teclado / mouse',
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: Radii.smAll,
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Icon(Icons.sports_esports, size: 15, color: color),
      ),
    );
  }
}

class _BigPictureQuickMenu extends StatelessWidget {
  final AppSection activeSection;
  final VoidCallback onClose;
  final ValueChanged<AppSection> onSelectSection;
  final VoidCallback onAddGame;
  final VoidCallback onOpenRetroAchievements;
  final VoidCallback onToggleFullscreen;

  const _BigPictureQuickMenu({
    required this.activeSection,
    required this.onClose,
    required this.onSelectSection,
    required this.onAddGame,
    required this.onOpenRetroAchievements,
    required this.onToggleFullscreen,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(
          onTap: onClose,
          child: Container(color: AppColors.bg.withValues(alpha: 0.72)),
        ),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: -280, end: 0),
          duration: Motion.medium,
          curve: Motion.standard,
          builder: (context, offset, child) => Positioned(
            top: 0,
            bottom: 0,
            left: offset,
            width: 280,
            child: child!,
          ),
          child: FocusScope(
            autofocus: true,
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
              decoration: const BoxDecoration(
                color: AppColors.sidebar,
                border: Border(
                  right: BorderSide(color: AppColors.border),
                ),
                boxShadow: Elevation.level3,
              ),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandLockup(
                  markSize: 32,
                  tagline: 'Console Archive',
                ),
                const SizedBox(height: Spacing.xl),
                _QuickMenuItem(
                  icon: Icons.home_rounded,
                  label: 'Início',
                  selected: activeSection == AppSection.home,
                  autofocus: true,
                  onTap: () => onSelectSection(AppSection.home),
                ),
                _QuickMenuItem(
                  icon: Icons.grid_view_rounded,
                  label: 'Biblioteca',
                  selected: activeSection == AppSection.library,
                  onTap: () => onSelectSection(AppSection.library),
                ),
                _QuickMenuItem(
                  icon: Icons.layers_rounded,
                  label: 'Motores',
                  selected: activeSection == AppSection.engines,
                  onTap: () => onSelectSection(AppSection.engines),
                ),
                _QuickMenuItem(
                  icon: Icons.person_outline_rounded,
                  label: 'Perfil',
                  selected: activeSection == AppSection.profile,
                  onTap: () => onSelectSection(AppSection.profile),
                ),
                _QuickMenuItem(
                  icon: Icons.add_circle_outline_rounded,
                  label: 'Adicionar',
                  onTap: onAddGame,
                ),
                _QuickMenuItem(
                  icon: Icons.settings_rounded,
                  label: 'Ajustes',
                  selected: activeSection == AppSection.settings,
                  onTap: () => onSelectSection(AppSection.settings),
                ),
                const Spacer(),
                const Divider(color: AppColors.borderSubtle),
                const SizedBox(height: Spacing.xs),
                _QuickMenuItem(
                  icon: Icons.fullscreen_rounded,
                  label: 'Tela cheia',
                  hint: 'F11',
                  onTap: onToggleFullscreen,
                ),
                _QuickMenuItem(
                  icon: Icons.power_settings_new_rounded,
                  label: 'Sair',
                  danger: true,
                  onTap: () => exit(0),
                ),
                const SizedBox(height: Spacing.sm),
                Row(
                  children: [
                    _KeyCap('START'),
                    const SizedBox(width: Spacing.xs),
                    _KeyCap('ESC'),
                    const SizedBox(width: Spacing.sm),
                    Text(
                      'Fechar menu',
                      style: AppTypography.mono.copyWith(
                        fontSize: 10.5,
                        color: AppColors.textDisabled,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickMenuItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final String? hint;
  final bool selected;
  final bool danger;
  final bool autofocus;
  final VoidCallback onTap;

  const _QuickMenuItem({
    required this.icon,
    required this.label,
    this.hint,
    this.selected = false,
    this.danger = false,
    this.autofocus = false,
    required this.onTap,
  });

  @override
  State<_QuickMenuItem> createState() => _QuickMenuItemState();
}

class _QuickMenuItemState extends State<_QuickMenuItem> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    final color = widget.danger
        ? AppColors.danger
        : (widget.selected || _focused ? AppColors.accent : AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.xxs),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          autofocus: widget.autofocus,
          borderRadius: Radii.smAll,
          onTap: widget.onTap,
          onHover: (h) => setState(() => _hovered = h),
          onFocusChange: (f) => setState(() => _focused = f),
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.standard,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? AppColors.accentSoft
                  : (active ? AppColors.surfaceAlt : Colors.transparent),
              borderRadius: Radii.smAll,
              border: Border.all(
                color: _focused
                    ? AppColors.accent
                    : (widget.selected
                        ? AppColors.accent.withValues(alpha: 0.35)
                        : Colors.transparent),
                width: _focused ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                if (widget.selected) ...[
                  Container(
                    width: 2,
                    height: 16,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: Radii.xsAll,
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                ],
                Icon(widget.icon, size: 18, color: color),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    widget.label,
                    style: AppTypography.title.copyWith(
                      fontSize: 13,
                      fontWeight: widget.selected || _focused
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: widget.selected || widget.danger || _focused
                          ? color
                          : (active ? AppColors.text : AppColors.textMuted),
                    ),
                  ),
                ),
                if (widget.hint != null) _KeyCap(widget.hint!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyCap extends StatelessWidget {
  final String text;

  const _KeyCap(this.text);

  @override
  Widget build(BuildContext context) {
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
          color: AppColors.textMuted,
        ),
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
            _label(controllerConnected ? 'Menu do app' : 'Menu / F11 Tela cheia'),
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
