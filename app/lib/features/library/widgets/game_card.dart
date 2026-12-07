import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../library_screen.dart';

class SystemTabs extends StatelessWidget {
  final List<String> tabs;
  final String selectedTab;
  final ValueChanged<String> onSelect;
  final bool showControllerHints;

  const SystemTabs({
    super.key,
    required this.tabs,
    required this.selectedTab,
    required this.onSelect,
    this.showControllerHints = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.library_books_outlined,
            size: 20, color: AppColors.textPrimary),
        const SizedBox(width: 10),
        const Text(
          'Sua Biblioteca',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 24),
        if (showControllerHints) ...[
          _bumperBadge('L1'),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tab in tabs) ...[
                  _SystemTabPill(
                    label: tab,
                    selected: tab == selectedTab,
                    onTap: () => onSelect(tab),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        if (showControllerHints) ...[
          const SizedBox(width: 6),
          _bumperBadge('R1'),
        ],
      ],
    );
  }

  Widget _bumperBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _SystemTabPill extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SystemTabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_SystemTabPill> createState() => _SystemTabPillState();
}

class _SystemTabPillState extends State<_SystemTabPill> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected || _focused;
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
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: widget.selected
                  ? const LinearGradient(
                      colors: [AppColors.bluePrimary, AppColors.blueAccent],
                    )
                  : null,
              color: widget.selected
                  ? null
                  : ((_hovered || _focused)
                      ? AppColors.cardSurfaceHover
                      : AppColors.cardSurface),
              border: Border.all(
                color: active ? AppColors.blueAccent : AppColors.border,
                width: _focused ? 2 : 1,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: AppColors.bluePrimary.withValues(alpha: 0.45),
                        blurRadius: 14,
                      ),
                    ]
                  : null,
            ),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: widget.selected ? Colors.white : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GameCard extends StatefulWidget {
  final GameItem game;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final VoidCallback onMenuTap;

  const GameCard({
    super.key,
    required this.game,
    required this.selected,
    required this.onTap,
    required this.onDoubleTap,
    required this.onMenuTap,
  });

  @override
  State<GameCard> createState() => _GameCardState();
}

class _GameCardState extends State<GameCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(widget.game.coreId);
    final active = widget.selected || _hovered || _focused;
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();

    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onDoubleTap();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          onDoubleTap: widget.onDoubleTap,
          child: AnimatedScale(
            scale: active ? 1.03 : 1.0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: AppTheme.neonCardDecoration(
                focused: active,
                radius: 13,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Cover art or rich console fallback
                  if (hasCover)
                    Image.file(
                      File(widget.game.coverPath!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _FallbackArt(brand: brand),
                    )
                  else
                    _FallbackArt(brand: brand),

                  // Bottom dark gradient for text readability
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.35, 0.72, 1.0],
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.62),
                          const Color(0xF2080B10),
                        ],
                      ),
                    ),
                  ),

                  // Favorite badge
                  if (widget.game.favorite)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: AppColors.yellowAlert,
                        ),
                      ),
                    ),

                  // Overlaid title + system pill + 3-dot menu
                  Positioned(
                    left: 11,
                    right: 10,
                    bottom: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.game.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: active
                                      ? AppColors.blueAccent.withValues(alpha: 0.7)
                                      : AppColors.border,
                                ),
                              ),
                              child: Text(
                                brand.deviceCode,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: widget.onMenuTap,
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(
                                  Icons.more_horiz_rounded,
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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

class _FallbackArt extends StatelessWidget {
  final ConsoleBrand brand;

  const _FallbackArt({required this.brand});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            brand.primary.withValues(alpha: 0.45),
            brand.secondary.withValues(alpha: 0.28),
            AppColors.cardSurface,
          ],
        ),
      ),
      alignment: const Alignment(0, -0.25),
      child: ConsoleLogo(brand: brand, size: 60),
    );
  }
}

class GameGrid extends StatelessWidget {
  final List<GameItem> games;
  final String? selectedGameId;
  final bool isGridView;
  final ValueChanged<GameItem> onSelect;
  final ValueChanged<GameItem> onLaunch;
  final ValueChanged<GameItem> onDetails;

  const GameGrid({
    super.key,
    required this.games,
    required this.selectedGameId,
    required this.isGridView,
    required this.onSelect,
    required this.onLaunch,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    if (games.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(
          child: Text(
            'Nenhum jogo encontrado nesta categoria.\nClique em "+ Adicionar Jogo" para importar suas ROMs.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ),
      );
    }

    if (!isGridView) {
      return ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: games.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final game = games[index];
          final brand = ConsoleBranding.of(game.coreId);
          final selected = game.id == selectedGameId;
          return GestureDetector(
            onTap: () => onSelect(game),
            onDoubleTap: () => onLaunch(game),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: AppTheme.neonCardDecoration(focused: selected),
              child: Row(
                children: [
                  ConsoleLogo(brand: brand, size: 38),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          game.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${brand.deviceName} • ${game.playTime}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Detalhes & Saves',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onPressed: () => onDetails(game),
                  ),
                  IconButton(
                    tooltip: 'Jogar',
                    icon: const Icon(Icons.play_arrow_rounded,
                        color: AppColors.greenAction),
                    onPressed: () => onLaunch(game),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1500
        ? 6
        : width >= 1180
            ? 5
            : width >= 880
                ? 4
                : width >= 600
                    ? 3
                    : 2;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 0.74,
      ),
      itemCount: games.length,
      itemBuilder: (context, index) {
        final game = games[index];
        return GameCard(
          game: game,
          selected: game.id == selectedGameId,
          onTap: () => onSelect(game),
          onDoubleTap: () => onLaunch(game),
          onMenuTap: () => onDetails(game),
        );
      },
    );
  }
}
