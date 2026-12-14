import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/profile/player_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import '../library/library_screen.dart';

class HomeScreen extends StatefulWidget {
  final List<GameItem> games;
  final ValueChanged<GameItem> onPlayGame;
  final ValueChanged<GameItem> onOpenDetails;
  final VoidCallback onOpenLibrary;
  final VoidCallback onAddGame;
  final ValueChanged<GameItem?>? onSelectedGameChanged;

  const HomeScreen({
    super.key,
    required this.games,
    required this.onPlayGame,
    required this.onOpenDetails,
    required this.onOpenLibrary,
    required this.onAddGame,
    this.onSelectedGameChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _focusedGameId;
  int _bottomTab = 0; // 0 = Recentes, 1 = Favoritos, 2 = Conquistas

  String _mobilePlayTime(int secs) {
    if (secs < 60) return 'Novo';
    final mins = secs ~/ 60;
    if (mins < 60) return '${mins}m';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m > 0 ? '${h}h ${m}m' : '${h}h';
  }

  Widget _buildPlayStoreMobileHome(BuildContext context, List<GameItem> list) {
    final filtered = switch (_bottomTab) {
      1 => list.where((g) => g.favorite).toList(),
      _ => list,
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Para você'),
                selected: _bottomTab == 0,
                onSelected: (_) => setState(() => _bottomTab = 0),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Favoritos'),
                selected: _bottomTab == 1,
                onSelected: (_) => setState(() => _bottomTab = 1),
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: const Icon(Icons.grid_view_rounded, size: 16),
                label: const Text('Ver biblioteca'),
                onPressed: widget.onOpenLibrary,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                'Jogos recentes',
                style: AppTypography.title.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
              onPressed: widget.onOpenLibrary,
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 204,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: filtered.take(10).length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final g = filtered[i];
              final brand = ConsoleBranding.of(g.coreId);
              final hasCover = !kIsWeb &&
                  g.coverPath != null &&
                  g.coverPath!.isNotEmpty &&
                  File(g.coverPath!).existsSync();
              return InkWell(
                borderRadius: Radii.mdAll,
                onTap: () => widget.onOpenDetails(g),
                child: SizedBox(
                  width: 118,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: Radii.mdAll,
                        child: Container(
                          width: 118,
                          height: 152,
                          color: AppColors.surfaceAlt,
                          child: hasCover
                              ? Image.file(
                                  File(g.coverPath!),
                                  fit: BoxFit.cover,
                                  alignment: Alignment.topCenter,
                                )
                              : Center(child: ConsoleLogo(brand: brand, size: 42)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        g.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        brand.deviceCode,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Sua coleção',
          style: AppTypography.title.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        for (final g in filtered.take(15)) ...[
          Builder(
            builder: (_) {
              final brand = ConsoleBranding.of(g.coreId);
              final hasCover = !kIsWeb &&
                  g.coverPath != null &&
                  g.coverPath!.isNotEmpty &&
                  File(g.coverPath!).existsSync();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: AppColors.surface,
                  borderRadius: Radii.mdAll,
                  child: InkWell(
                    borderRadius: Radii.mdAll,
                    onTap: () => widget.onOpenDetails(g),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: Radii.smAll,
                            child: Container(
                              width: 58,
                              height: 58,
                              color: AppColors.surfaceAlt,
                              child: hasCover
                                  ? Image.file(
                                      File(g.coverPath!),
                                      fit: BoxFit.cover,
                                      alignment: Alignment.topCenter,
                                    )
                                  : Center(child: ConsoleLogo(brand: brand, size: 28)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.title.copyWith(fontSize: 14),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${brand.deviceName} • ${_mobilePlayTime(g.playSeconds)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              foregroundColor: AppColors.onAccent,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              minimumSize: const Size(0, 34),
                            ),
                            onPressed: () => widget.onPlayGame(g),
                            child: const Text('Jogar', style: TextStyle(fontSize: 12.5)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final realGames = widget.games.where((g) => g.romPath != null).toList();
    final list = realGames.isNotEmpty ? realGames : widget.games;

    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sports_esports_outlined,
                  size: 48, color: AppColors.textMuted),
              const SizedBox(height: Spacing.md),
              Text('Sua coleção está vazia', style: AppTypography.h3),
              const SizedBox(height: Spacing.xs),
              Text(
                'Adicione ROMs ou arraste arquivos para começar.',
                style: AppTypography.body.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: Spacing.lg),
              FilledButton.icon(
                onPressed: widget.onAddGame,
                icon: const Icon(Icons.add),
                label: const Text('Adicionar Jogo'),
              ),
            ],
          ),
        ),
      );
    }

    if (MediaQuery.sizeOf(context).width < 760) {
      return _buildPlayStoreMobileHome(context, list);
    }

    final focused = list.firstWhere(
      (g) => g.id == _focusedGameId,
      orElse: () => list.first,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xxl,
        Spacing.lg,
        Spacing.xxl,
        Spacing.xxl,
      ),
      children: [
        Text(
          'Jogos recentes',
          style: AppTypography.h3.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: Spacing.md),

        // Carrossel horizontal: 1º card largo (wide) + capas 2:3 limpas + "Veja mais"
        SizedBox(
          height: 338,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: list.take(10).length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final recent = list.take(10).toList();
              if (index == recent.length) {
                return _SeeMoreCard(onTap: widget.onOpenLibrary);
              }
              final game = recent[index];
              final isLead = index == 0;
              final isSelected = game.id == focused.id;
              return _HomeCarouselTile(
                game: game,
                wide: isLead,
                selected: isSelected,
                onFocus: () {
                  if (_focusedGameId != game.id) {
                    setState(() => _focusedGameId = game.id);
                    widget.onSelectedGameChanged?.call(game);
                  }
                },
                onActivate: () => widget.onOpenDetails(game),
                onSecondary: () => widget.onPlayGame(game),
              );
            },
          ),
        ),

        const SizedBox(height: Spacing.lg),

        // Abas limpas em cápsula centralizada (particularidade Console Archive)
        Center(
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.85),
              borderRadius: Radii.pillAll,
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SubTabPill(
                  label: 'RECENTES',
                  selected: _bottomTab == 0,
                  onTap: () => setState(() => _bottomTab = 0),
                ),
                _SubTabPill(
                  label: 'FAVORITOS',
                  selected: _bottomTab == 1,
                  onTap: () => setState(() => _bottomTab = 1),
                ),
                _SubTabPill(
                  label: 'CONQUISTAS',
                  selected: _bottomTab == 2,
                  onTap: () => setState(() => _bottomTab = 2),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: Spacing.lg),

        AnimatedSwitcher(
          duration: Motion.medium,
          switchInCurve: Motion.standard,
          child: KeyedSubtree(
            key: ValueKey<int>(_bottomTab),
            child: switch (_bottomTab) {
              0 => _buildHighlightsRow(list),
              1 => _buildFavoritesRow(list),
              _ => _buildAchievementsRow(),
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHighlightsRow(List<GameItem> list) {
    return SizedBox(
      height: 214,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.take(8).length,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (_, i) {
          final g = list[i];
          return _WideHighlightCard(
            game: g,
            tag: g.shortSystem,
            subtitle: g.playTime,
            onTap: () => widget.onOpenDetails(g),
          );
        },
      ),
    );
  }

  Widget _buildFavoritesRow(List<GameItem> list) {
    final favs = list.where((g) => g.favorite).toList();
    if (favs.isEmpty) {
      return Container(
        height: 140,
        alignment: Alignment.center,
        decoration: AppTheme.cardDecoration(radius: Radii.md),
        child: Text(
          'Nenhum favorito ainda — abra um jogo para favoritar.',
          style: AppTypography.body.copyWith(color: AppColors.textMuted),
        ),
      );
    }
    return SizedBox(
      height: 214,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: favs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (_, i) {
          final g = favs[i];
          return _WideHighlightCard(
            game: g,
            tag: 'FAVORITO',
            subtitle: g.playTime,
            onTap: () => widget.onOpenDetails(g),
          );
        },
      ),
    );
  }

  Widget _buildAchievementsRow() {
    return ListenableBuilder(
      listenable: PlayerProfileStore.instance,
      builder: (context, _) {
        final achs = PlayerProfileStore.instance.unlockedAchievements;
        if (achs.isEmpty) {
          return Container(
            height: 140,
            alignment: Alignment.center,
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Text(
              PlayerProfileStore.instance.raConnected
                  ? 'Nenhuma conquista desbloqueada ainda neste dispositivo.'
                  : 'Conecte o RetroAchievements em Ajustes para acompanhar conquistas aqui.',
              style: AppTypography.body.copyWith(color: AppColors.textMuted),
            ),
          );
        }
        return SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: achs.take(10).length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final a = achs[i];
              return Container(
                width: 260,
                padding: const EdgeInsets.all(Spacing.md),
                decoration: AppTheme.cardDecoration(radius: Radii.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.emoji_events,
                            size: 18, color: AppColors.accent),
                        const SizedBox(width: Spacing.xs),
                        Text(
                          '${a.points} PTS${a.hardcore ? ' • HC' : ''}',
                          style: AppTypography.mono.copyWith(
                            fontSize: 10.5,
                            color: AppColors.accent,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      a.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.title.copyWith(fontSize: 13.5),
                    ),
                    Text(
                      a.gameTitle.isNotEmpty ? a.gameTitle : a.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _HomeCarouselTile extends StatefulWidget {
  final GameItem game;
  final bool wide;
  final bool selected;
  final VoidCallback onFocus;
  final VoidCallback onActivate;
  final VoidCallback onSecondary;

  const _HomeCarouselTile({
    required this.game,
    required this.wide,
    required this.selected,
    required this.onFocus,
    required this.onActivate,
    required this.onSecondary,
  });

  @override
  State<_HomeCarouselTile> createState() => _HomeCarouselTileState();
}

class _HomeCarouselTileState extends State<_HomeCarouselTile> with _CoverSize<_HomeCarouselTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(widget.game.coreId);
    final active = _hovered || _focused || widget.selected;
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();
    final cardWidth = hasCover ? coverWidth(widget.game.coverPath!, 276) : 196.0;

    return FocusableActionDetector(
      onShowHoverHighlight: (v) {
        setState(() => _hovered = v);
        if (v) widget.onFocus();
      },
      onShowFocusHighlight: (v) {
        setState(() => _focused = v);
        if (v) widget.onFocus();
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onActivate();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onActivate,
          onSecondaryTap: widget.onSecondary,
          child: SizedBox(
            width: cardWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedScale(
                  scale: (_hovered || _focused) ? 0.99 : 1.0,
                  duration: Motion.fast,
                  curve: Motion.standard,
                  child: AnimatedContainer(
                    duration: Motion.fast,
                    curve: Motion.standard,
                    width: cardWidth,
                    height: 276,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: Radii.smAll,
                      border: Border.all(strokeAlign: BorderSide.strokeAlignOutside,
                        color: active ? AppColors.accent : AppColors.borderSubtle,
                        width: (_focused || _hovered) ? 2 : 1,
                      ),
                      boxShadow: (_focused || _hovered)
                          ? AppTheme.focusRing()
                          : Elevation.level1,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasCover)
                          Image.file(
                            File(widget.game.coverPath!),
                            fit: BoxFit.cover,
                            alignment: Alignment.topCenter,
                          )
                        else
                          Container(
                            color: AppColors.surfaceAlt,
                            alignment: Alignment.center,
                            child: ConsoleLogo(
                              brand: brand,
                              size: widget.wide ? 68 : 52,
                              showCode: true,
                            ),
                          ),
                        if (widget.wide && !hasCover)
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.scrim,
                                borderRadius: Radii.xsAll,
                                border: Border.all(
                                  color: brand.primary.withValues(alpha: 0.6),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.sports_esports,
                                      size: 13, color: brand.primary),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.game.shortSystem,
                                    style: AppTypography.mono.copyWith(
                                      fontSize: 10,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ...[
                  Text(
                    widget.game.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.title.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${widget.game.shortSystem.toUpperCase()} • ${widget.game.playTime.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono.copyWith(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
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

class _SeeMoreCard extends StatefulWidget {
  final VoidCallback onTap;

  const _SeeMoreCard({required this.onTap});

  @override
  State<_SeeMoreCard> createState() => _SeeMoreCardState();
}

class _SeeMoreCardState extends State<_SeeMoreCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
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
          child: Align(
            alignment: Alignment.center,
            child: Align(
              alignment: Alignment.topCenter,
              child: AnimatedContainer(
              duration: Motion.fast,
              width: 196,
              height: 276,
              padding: const EdgeInsets.all(Spacing.md),
              decoration: BoxDecoration(
                color: active ? AppColors.surfaceAlt : AppColors.surface,
                borderRadius: Radii.smAll,
                border: Border.all(strokeAlign: BorderSide.strokeAlignOutside,
                  color: active ? AppColors.accent : AppColors.borderSubtle,
                  width: active ? 2 : 1,
                ),
              ),
              child: Center(
                child: Text(
                  'Veja mais na sua biblioteca',
                  textAlign: TextAlign.center,
                  style: AppTypography.body.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: active ? AppColors.text : AppColors.textMuted,
                  ),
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

class _SubTabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SubTabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.standard,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceAlt : Colors.transparent,
            borderRadius: Radii.pillAll,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTypography.mono.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: selected ? AppColors.text : AppColors.textMuted,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WideHighlightCard extends StatefulWidget {
  final GameItem game;
  final String tag;
  final String subtitle;
  final VoidCallback onTap;

  const _WideHighlightCard({
    required this.game,
    required this.tag,
    required this.subtitle,
    required this.onTap,
  });

  @override
  State<_WideHighlightCard> createState() => _WideHighlightCardState();
}

class _WideHighlightCardState extends State<_WideHighlightCard> with _CoverSize<_WideHighlightCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    final brand = ConsoleBranding.of(widget.game.coreId);
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();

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
          child: SizedBox(
            width: hasCover ? coverWidth(widget.game.coverPath!, 158) : 158,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.tag.toUpperCase(),
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: Motion.fast,
                  height: 158,
                  width: hasCover ? coverWidth(widget.game.coverPath!, 158) : 158,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: Radii.smAll,
                    border: Border.all(strokeAlign: BorderSide.strokeAlignOutside,
                      color: active ? AppColors.accent : AppColors.borderSubtle,
                      width: active ? 2 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: hasCover
                      ? Image.file(
                          File(widget.game.coverPath!),
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                        )
                      : Center(
                          child: ConsoleLogo(brand: brand, size: 42),
                        ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.game.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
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

mixin _CoverSize<T extends StatefulWidget> on State<T> {
  ImageStream? _stream;
  String? _path;
  double _ratio = 0.72;
  late final _listener = ImageStreamListener((image, synchronous) {
    final ratio = image.image.width / image.image.height;
    image.dispose();
    if (!mounted || ratio == _ratio) return;
    if (synchronous) {
      _ratio = ratio;
    } else {
      setState(() => _ratio = ratio);
    }
  }, onError: (Object error, StackTrace? stack) {});

  double coverWidth(String path, double height) {
    if (_path != path) {
      _stream?.removeListener(_listener);
      _path = path;
      _ratio = 0.72;
      _stream = FileImage(File(path)).resolve(ImageConfiguration.empty)
        ..addListener(_listener);
    }
    return height * _ratio;
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }
}