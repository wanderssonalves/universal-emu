import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/performance/memory_thermal_managers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../library_screen.dart';

enum LibraryViewStyle { tiledGrid, largeGrid, list }

class SystemTabs extends StatelessWidget {
  final List<String> tabs;
  final String selectedTab;
  final ValueChanged<String> onSelect;
  final bool showControllerHints;
  final Widget? trailing;

  const SystemTabs({
    super.key,
    required this.tabs,
    required this.selectedTab,
    required this.onSelect,
    this.showControllerHints = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showControllerHints) ...[
          _bumperBadge('L1'),
          const SizedBox(width: Spacing.sm),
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
                  const SizedBox(width: Spacing.sm),
                ],
              ],
            ),
          ),
        ),
        if (showControllerHints) ...[
          const SizedBox(width: Spacing.xs),
          _bumperBadge('R1'),
        ],
        if (trailing != null) ...[
          const SizedBox(width: Spacing.md),
          trailing!,
        ],
      ],
    );
  }

  Widget _bumperBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm,
        vertical: Spacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: AppTypography.mono.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.textMuted,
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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: Radii.smAll,
              color: widget.selected
                  ? AppColors.accentSoft
                  : ((_hovered || _focused)
                      ? AppColors.surfaceAlt
                      : AppColors.surface),
              border: Border.all(
                color: _focused
                    ? AppColors.accent
                    : (widget.selected
                        ? AppColors.accent.withValues(alpha: 0.65)
                        : AppColors.border),
                width: _focused ? 2 : 1,
              ),
              boxShadow: _focused ? AppTheme.focusRing() : null,
            ),
            child: Text(
              widget.label,
              style: AppTypography.mono.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: widget.selected ? AppColors.accent : AppColors.textMuted,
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
  final bool sharpCorners;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final VoidCallback onMenuTap;

  const GameCard({
    super.key,
    required this.game,
    required this.selected,
    this.sharpCorners = false,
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
    final ringActive = widget.selected || _focused;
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
            scale: active ? 1.025 : 1.0,
            duration: Motion.fast,
            curve: Motion.standard,
            child: AnimatedContainer(
              duration: Motion.fast,
              curve: Motion.standard,
              decoration: AppTheme.cardDecoration(
                focused: ringActive,
                radius: widget.sharpCorners ? 2 : Radii.sm,
                backgroundColor:
                    _hovered ? AppColors.surfaceAlt : AppColors.surface,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Cover art or disciplined charcoal console fallback
                  if (hasCover)
                    Image.file(
                      File(widget.game.coverPath!),
                      fit: BoxFit.cover,
                      cacheWidth: MemoryPressureManager.instance.coverDecodeWidth,
                      filterQuality: LowResourceUiMode.enabled.value
                          ? FilterQuality.low
                          : FilterQuality.medium,
                      errorBuilder: (_, __, ___) => _FallbackArt(brand: brand),
                    )
                  else
                    _FallbackArt(brand: brand),

                  // Favorite badge (minimal)
                  if (widget.game.favorite)
                    Positioned(
                      top: Spacing.xs + 2,
                      right: Spacing.xs + 2,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.bg.withValues(alpha: 0.78),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.star_rounded,
                          size: 13,
                          color: AppColors.accent,
                        ),
                      ),
                    ),

                  // Minimal info overlay: always visible if no cover, or cleanly faded in on hover/focus
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: AnimatedOpacity(
                      opacity: (!hasCover || active) ? 1.0 : 0.0,
                      duration: Motion.fast,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(
                          Spacing.sm + 2,
                          Spacing.lg,
                          Spacing.sm,
                          Spacing.sm,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              AppColors.bg.withValues(alpha: 0.86),
                              AppColors.bg.withValues(alpha: 0.96),
                            ],
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    widget.game.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.title.copyWith(
                                      fontSize: 13,
                                      height: 1.15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    brand.deviceCode,
                                    style: AppTypography.mono.copyWith(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: widget.onMenuTap,
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(
                                  Icons.more_horiz_rounded,
                                  size: 17,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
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
      color: AppColors.surfaceAlt,
      alignment: const Alignment(0, -0.22),
      child: ConsoleLogo(brand: brand, size: 56),
    );
  }
}

class GameGrid extends StatelessWidget {
  final List<GameItem> games;
  final String? selectedGameId;
  final bool isGridView;
  final LibraryViewStyle viewStyle;
  final ValueChanged<GameItem> onSelect;
  final ValueChanged<GameItem> onLaunch;
  final ValueChanged<GameItem> onDetails;
  final VoidCallback? onAddGame;
  final bool hasAnyGames;

  const GameGrid({
    super.key,
    required this.games,
    required this.selectedGameId,
    required this.isGridView,
    this.viewStyle = LibraryViewStyle.tiledGrid,
    required this.onSelect,
    required this.onLaunch,
    required this.onDetails,
    this.onAddGame,
    this.hasAnyGames = false,
  });

  @override
  Widget build(BuildContext context) {
    if (games.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xl,
          vertical: Spacing.xxxl,
        ),
        decoration: AppTheme.cardDecoration(radius: Radii.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: Radii.mdAll,
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(
                hasAnyGames
                    ? Icons.search_off_rounded
                    : Icons.inventory_2_outlined,
                size: 24,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: Spacing.lg),
            Text(
              hasAnyGames
                  ? 'Nenhum jogo corresponde ao filtro'
                  : 'Seu arquivo de jogos está vazio',
              textAlign: TextAlign.center,
              style: AppTypography.h3.copyWith(fontSize: 18),
            ),
            const SizedBox(height: Spacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                hasAnyGames
                    ? 'Tente limpar a busca ou selecionar outro console nas abas acima.'
                    : 'Importe suas ROMs ou escaneie uma pasta para catalogar sua coleção por console.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyMuted.copyWith(fontSize: 13.5),
              ),
            ),
            if (!hasAnyGames && onAddGame != null) ...[
              const SizedBox(height: Spacing.xl),
              FilledButton.icon(
                onPressed: onAddGame,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Adicionar Jogo'),
              ),
            ],
          ],
        ),
      );
    }

    if (!isGridView || viewStyle == LibraryViewStyle.list) {
      return ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: games.length,
        separatorBuilder: (_, __) => const SizedBox(height: Spacing.sm),
        itemBuilder: (context, index) {
          final game = games[index];
          return _GameListRow(
            game: game,
            selected: game.id == selectedGameId,
            onSelect: () => onSelect(game),
            onLaunch: () => onLaunch(game),
            onDetails: () => onDetails(game),
          );
        },
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final isTiled = viewStyle == LibraryViewStyle.tiledGrid;
    final columns = isTiled
        ? (width >= 1320
            ? 6
            : width >= 1080
                ? 5
                : width >= 820
                    ? 4
                    : width >= 580
                        ? 3
                        : 2)
        : (width >= 1440
            ? 5
            : width >= 1060
                ? 4
                : width >= 740
                    ? 3
                    : 2);

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: Spacing.md + 4,
        mainAxisSpacing: isTiled ? Spacing.lg : Spacing.md + 4,
        childAspectRatio: 0.67,
      ),
      itemCount: games.length,
      itemBuilder: (context, index) {
        final game = games[index];
        return GameCard(
          game: game,
          selected: game.id == selectedGameId,
          sharpCorners: isTiled,
          onTap: () => onSelect(game),
          onDoubleTap: () => onLaunch(game),
          onMenuTap: () => onDetails(game),
        );
      },
    );
  }
}

class _GameListRow extends StatefulWidget {
  final GameItem game;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onLaunch;
  final VoidCallback onDetails;

  const _GameListRow({
    required this.game,
    required this.selected,
    required this.onSelect,
    required this.onLaunch,
    required this.onDetails,
  });

  @override
  State<_GameListRow> createState() => _GameListRowState();
}

class _GameListRowState extends State<_GameListRow> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(widget.game.coreId);
    final ringActive = widget.selected || _focused;

    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onLaunch();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onSelect,
          onDoubleTap: widget.onLaunch,
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.standard,
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md + 2,
              vertical: Spacing.sm + 2,
            ),
            decoration: AppTheme.cardDecoration(
              focused: ringActive,
              radius: Radii.md,
              backgroundColor:
                  _hovered ? AppColors.surfaceAlt : AppColors.surface,
            ),
            child: Row(
              children: [
                ConsoleLogo(brand: brand, size: 38),
                const SizedBox(width: Spacing.md + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.game.title,
                        style: AppTypography.title.copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${brand.deviceName} • ${widget.game.playTime}',
                        style: AppTypography.mono.copyWith(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Detalhes & Saves',
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.textMuted,
                  ),
                  onPressed: widget.onDetails,
                ),
                IconButton(
                  tooltip: 'Jogar',
                  icon: const Icon(
                    Icons.play_arrow_rounded,
                    color: AppColors.accent,
                  ),
                  onPressed: widget.onLaunch,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
