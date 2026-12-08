import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../profile/player_profile.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

enum AppSection { library, engines, settings }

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
    final glowColor = widget.ambientColor ?? AppColors.bluePrimary;

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Fundo dinâmico estilo Steam Big Picture
          AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.3, -0.75),
                radius: 1.45,
                colors: [
                  glowColor.withValues(alpha: 0.22),
                  const Color(0xFF0E131D),
                  AppColors.bgPrimary,
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),

          Column(
            children: [
              // Steam Big Picture Header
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

              Expanded(child: widget.child),

              ControllerFooter(
                l1R1Label: widget.footerL1R1Label,
                yLabel: widget.footerYLabel,
                controllerConnected: widget.controllerConnected,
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
    final compact = width < 980;

    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: const Color(0xCC0A0E16),
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        children: [
          // Steam Guide / Menu button
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onToggleQuickMenu,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: Image.asset(
                      'assets/logo.png',
                      width: 28,
                      height: 28,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.sports_esports,
                        size: 22,
                        color: AppColors.blueAccent,
                      ),
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 9),
                    const Text(
                      'Menu',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(width: 18),

          // Big Picture Section Pills
          _HeaderNavPill(
            icon: Icons.sports_esports_rounded,
            label: 'Biblioteca',
            selected: activeSection == AppSection.library,
            onTap: () => onSelectSection(AppSection.library),
          ),
          const SizedBox(width: 6),
          _HeaderNavPill(
            icon: Icons.layers_rounded,
            label: 'Motores',
            selected: activeSection == AppSection.engines,
            onTap: () => onSelectSection(AppSection.engines),
          ),
          const SizedBox(width: 6),
          _HeaderNavPill(
            icon: Icons.settings_rounded,
            label: 'Ajustes',
            selected: activeSection == AppSection.settings,
            onTap: () => onSelectSection(AppSection.settings),
          ),

          const SizedBox(width: 18),

          // Search + Add Game
          if (showSearch) ...[
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: TextField(
                    controller: searchController,
                    onChanged: onSearchChanged,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: 'Buscar jogos ou consoles...',
                      hintStyle: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: AppColors.textSecondary,
                        size: 18,
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 9),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FocusableButton(
              onPressed: onAddGame,
              backgroundColor: AppColors.bluePrimary,
              glowColor: AppColors.bluePrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add_rounded, size: 17, color: Colors.white),
                  if (!compact) ...[
                    const SizedBox(width: 5),
                    const Text(
                      'Adicionar',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
            ),
            if (showViewToggle) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: isGridView ? 'Modo Lista' : 'Modo Grade',
                onPressed: onToggleViewMode,
                icon: Icon(
                  isGridView ? Icons.grid_view_rounded : Icons.view_list_rounded,
                  size: 19,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ] else
            const Spacer(),

          const SizedBox(width: 12),

          // Status Icons (Controller, Fullscreen, Clock)
          Tooltip(
            message: controllerConnected
                ? 'Controle conectado'
                : 'Modo teclado / mouse',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: (controllerConnected
                        ? AppColors.greenAction
                        : Colors.white24)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.sports_esports,
                size: 16,
                color: controllerConnected
                    ? AppColors.greenAction
                    : AppColors.textSecondary,
              ),
            ),
          ),

          if (onToggleFullscreen != null) ...[
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Tela Cheia (F11)',
              onPressed: onToggleFullscreen,
              icon: const Icon(
                Icons.fullscreen_rounded,
                size: 20,
                color: AppColors.textSecondary,
              ),
            ),
          ],

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              clockText,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),

          // Profile + Real XP Pill
          ListenableBuilder(
            listenable: PlayerProfileStore.instance,
            builder: (context, _) {
              final profile = PlayerProfileStore.instance;
              final lp = profile.levelProgress;
              return InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => _showProfileDialog(
                  context,
                  profile,
                  onOpenRetroAchievements: onOpenRetroAchievements,
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: profile.raConnected
                          ? AppColors.yellowAlert.withValues(alpha: 0.5)
                          : Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [Color(0xFF7C3AED), AppColors.bluePrimary],
                          ),
                        ),
                        child: const Icon(Icons.person, size: 17, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                profile.displayName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              if (profile.raConnected) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.emoji_events,
                                  size: 12,
                                  color: AppColors.yellowAlert,
                                ),
                              ],
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Nv.${lp.level}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.blueAccent,
                                ),
                              ),
                              const SizedBox(width: 6),
                              SizedBox(
                                width: 44,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: lp.fraction,
                                    minHeight: 3.5,
                                    backgroundColor: Colors.white12,
                                    valueColor: const AlwaysStoppedAnimation<Color>(
                                      AppColors.blueAccent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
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
  final VoidCallback onTap;

  const _HeaderNavPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_HeaderNavPill> createState() => _HeaderNavPillState();
}

class _HeaderNavPillState extends State<_HeaderNavPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? Colors.white.withValues(alpha: 0.14)
                : (_hovered ? Colors.white.withValues(alpha: 0.06) : Colors.transparent),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: widget.selected
                  ? Colors.white.withValues(alpha: 0.35)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 16,
                color: widget.selected ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: widget.selected ? FontWeight.w800 : FontWeight.w600,
                  color: widget.selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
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
          child: Container(color: Colors.black.withValues(alpha: 0.65)),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          left: 0,
          width: 310,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
            decoration: BoxDecoration(
              color: const Color(0xF20D131F),
              border: Border(
                right: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
              boxShadow: const [
                BoxShadow(color: Colors.black87, blurRadius: 32),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Image.asset('assets/logo.png', width: 34, height: 34),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Universal_Emu',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Big Picture Mode',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.blueAccent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _QuickMenuItem(
                  icon: Icons.sports_esports_rounded,
                  label: 'Biblioteca',
                  selected: activeSection == AppSection.library,
                  onTap: () => onSelectSection(AppSection.library),
                ),
                _QuickMenuItem(
                  icon: Icons.add_circle_outline_rounded,
                  label: 'Adicionar Jogos',
                  onTap: onAddGame,
                ),
                _QuickMenuItem(
                  icon: Icons.layers_rounded,
                  label: 'Motores & Cores',
                  selected: activeSection == AppSection.engines,
                  onTap: () => onSelectSection(AppSection.engines),
                ),
                _QuickMenuItem(
                  icon: Icons.emoji_events_outlined,
                  label: 'RetroAchievements & XP',
                  onTap: onOpenRetroAchievements,
                ),
                _QuickMenuItem(
                  icon: Icons.settings_rounded,
                  label: 'Ajustes & Controles',
                  selected: activeSection == AppSection.settings,
                  onTap: () => onSelectSection(AppSection.settings),
                ),
                const Spacer(),
                const Divider(color: Colors.white12),
                _QuickMenuItem(
                  icon: Icons.fullscreen_rounded,
                  label: 'Alternar Tela Cheia (F11)',
                  onTap: onToggleFullscreen,
                ),
                _QuickMenuItem(
                  icon: Icons.power_settings_new_rounded,
                  label: 'Sair do Universal_Emu',
                  danger: true,
                  onTap: () => exit(0),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool danger;
  final VoidCallback onTap;

  const _QuickMenuItem({
    required this.icon,
    required this.label,
    this.selected = false,
    this.danger = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.redDanger
        : (selected ? Colors.white : AppColors.textSecondary);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected
            ? AppColors.bluePrimary.withValues(alpha: 0.25)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: color,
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

void _showProfileDialog(
  BuildContext context,
  PlayerProfileStore profile, {
  VoidCallback? onOpenRetroAchievements,
}) {
  final lp = profile.levelProgress;
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.cardSurface,
      title: Row(
        children: [
          const Icon(Icons.military_tech, color: AppColors.yellowAlert),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${profile.displayName} • Nível ${lp.level}',
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 17),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'XP Total: ${lp.totalXp} XP',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${lp.xpIntoLevel} / ${lp.xpForNextLevel} XP para Nível ${lp.level + 1}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: lp.fraction,
                minHeight: 8,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.blueAccent),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.bgSecondary,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.emoji_events,
                    color: profile.raConnected
                        ? AppColors.yellowAlert
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.raConnected
                              ? 'RetroAchievements: ${profile.raUsername}'
                              : 'RetroAchievements não conectado',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          profile.raConnected
                              ? '${profile.raScore} pts Hardcore • ${profile.raScoreCasual} pts Softcore'
                              : 'Conecte sua conta para ganhar XP com conquistas',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!profile.raConnected && onOpenRetroAchievements != null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        onOpenRetroAchievements();
                      },
                      child: const Text('Conectar'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Histórico recente de XP',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            if (profile.recentLog.isEmpty)
              const Text(
                'Jogue ou desbloqueie conquistas para ganhar XP!',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: profile.recentLog.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 8, color: Colors.white10),
                  itemBuilder: (_, i) {
                    final entry = profile.recentLog[i];
                    return Row(
                      children: [
                        Icon(
                          entry.kind == 'achievement'
                              ? Icons.emoji_events
                              : entry.kind == 'milestone'
                                  ? Icons.star
                                  : Icons.timer,
                          size: 16,
                          color: entry.kind == 'achievement'
                              ? AppColors.yellowAlert
                              : AppColors.blueAccent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        Text(
                          '+${entry.xp} XP',
                          style: const TextStyle(
                            color: AppColors.greenAction,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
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
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: const Color(0xD9080B10),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _bumperPill('L1 / R1'),
            const SizedBox(width: 7),
            Text(
              l1R1Label,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 22),
            _bumperPill('LT / RT'),
            const SizedBox(width: 7),
            const Text(
              'Alternar Abas',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 22),
            _actionDot('A', AppColors.greenAction),
            const SizedBox(width: 6),
            const Text(
              'Jogar / Confirmar',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 22),
            _actionDot('B', AppColors.redDanger),
            const SizedBox(width: 6),
            const Text(
              'Voltar',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
            if (yLabel != null) ...[
              const SizedBox(width: 22),
              _actionDot('Y', AppColors.yellowAlert),
              const SizedBox(width: 6),
              Text(
                yLabel!,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(width: 22),
            _bumperPill('START'),
            const SizedBox(width: 7),
            Text(
              controllerConnected ? 'Menu Steam' : 'Menu / F11 Tela Cheia',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bumperPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _actionDot(String letter, Color color) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.2),
        border: Border.all(color: color, width: 1.4),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
