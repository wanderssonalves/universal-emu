import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import '../player/player_screen.dart';
import 'game_detail_sheet.dart';
import 'widgets/game_card.dart';
import 'widgets/hero_banner.dart';

class GameItem {
  final String id;
  final String title;
  final String system;
  final String coreId;
  final String coreName;
  final String? romPath;
  final String? coverPath;
  final String genre;
  final int playSeconds;
  final List<String> discs;
  final Color accent;
  final bool favorite;

  const GameItem({
    required this.id,
    required this.title,
    required this.system,
    required this.coreId,
    required this.coreName,
    this.romPath,
    this.coverPath,
    this.genre = 'Clássico',
    this.playSeconds = 0,
    this.discs = const <String>['Disco 1'],
    this.accent = AppColors.accent,
    this.favorite = false,
  });

  String get shortSystem {
    switch (coreId) {
      case 'mgba':
        return 'GBA';
      case 'snes9x':
        return 'SNES';
      case 'mupen64plus_next':
        return 'N64';
      case 'pcsx_rearmed':
      case 'swanstation':
        return 'PS1';
      case 'melonds':
        return 'NDS';
      case 'fceumm':
        return 'NES';
      case 'gambatte':
        return 'GBC';
      case 'ppsspp':
        return 'PSP';
      case 'ryujinx':
        return 'Switch';
      default:
        return ConsoleBranding.of(coreId).deviceCode.replaceFirst('UE-', '');
    }
  }

  String get playTime {
    if (playSeconds <= 0) return romPath != null ? 'Novo jogo' : 'Pronto';
    final mins = playSeconds ~/ 60;
    if (mins < 60) return 'Jogados ${mins.clamp(1, 59)}m';
    final h = mins ~/ 60;
    return 'Jogados ${h}h';
  }

  GameItem copyWith({
    String? coverPath,
    int? playSeconds,
    bool? favorite,
  }) {
    return GameItem(
      id: id,
      title: title,
      system: system,
      coreId: coreId,
      coreName: coreName,
      romPath: romPath,
      coverPath: coverPath ?? this.coverPath,
      genre: genre,
      playSeconds: playSeconds ?? this.playSeconds,
      discs: discs,
      accent: accent,
      favorite: favorite ?? this.favorite,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'system': system,
        'coreId': coreId,
        'coreName': coreName,
        'romPath': romPath,
        'coverPath': coverPath,
        'genre': genre,
        'playSeconds': playSeconds,
        'discs': discs,
        'favorite': favorite,
      };

  factory GameItem.fromJson(Map<String, dynamic> m) {
    final savedId = (m['coreId'] as String?) ?? 'mgba';
    final coreId = switch (savedId) {
      'cemu' => 'ue_wiiu',
      'vita3k' => 'ue_vita',
      'rpcs3' => 'ue_ps3',
      _ => savedId,
    };
    final brand = ConsoleBranding.of(coreId);
    return GameItem(
      id: (m['id'] as String?) ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      title: (m['title'] as String?) ?? 'Jogo',
      system: (m['system'] as String?) ?? brand.deviceName,
      coreId: coreId,
      coreName:
          (m['coreName'] as String? ?? coreId).replaceFirst(' (Launcher)', ''),
      romPath: m['romPath'] as String?,
      coverPath: m['coverPath'] as String?,
      genre: (m['genre'] as String?) ?? brand.deviceCode,
      playSeconds: (m['playSeconds'] as int?) ?? 0,
      discs: (m['discs'] as List<dynamic>?)?.cast<String>() ?? const ['Disco 1'],
      accent: brand.primary,
      favorite: (m['favorite'] as bool?) ?? false,
    );
  }
}

class LibraryScreen extends StatefulWidget {
  final List<GameItem> games;
  final Set<String> readyCoreIds;
  final Map<String, String> standaloneExes;
  final String searchQuery;
  final bool isGridView;
  final String selectedCategory;
  final ValueChanged<String> onCategoryChanged;
  final Future<bool> Function(String coreId, String systemName) onEnsureCoreReady;
  final void Function(String gameId, int addedSeconds)? onSessionFinished;
  final bool controllerConnected;
  final void Function(String gameId)? onToggleFavorite;
  final void Function(String gameId)? onRemoveGame;
  final Future<void> Function(String gameId)? onPickCustomCover;
  final ValueChanged<GameItem?>? onSelectedGameChanged;
  final VoidCallback? onAddGame;

  const LibraryScreen({
    super.key,
    required this.games,
    required this.readyCoreIds,
    this.standaloneExes = const <String, String>{},
    required this.searchQuery,
    required this.isGridView,
    required this.selectedCategory,
    required this.onCategoryChanged,
    required this.onEnsureCoreReady,
    this.onSessionFinished,
    this.controllerConnected = false,
    this.onToggleFavorite,
    this.onRemoveGame,
    this.onPickCustomCover,
    this.onSelectedGameChanged,
    this.onAddGame,
  });

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String? _selectedGameId;

  List<String> get _tabs {
    final set = <String>{'Todos'};
    for (final g in widget.games) {
      if (g.romPath != null) {
        set.add(g.shortSystem);
      }
    }
    return set.toList();
  }

  void _handleAddGameCta() {
    if (widget.onAddGame != null) {
      widget.onAddGame!();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Use "+ Adicionar Jogo" no topo ou escaneie uma pasta em Ajustes > Pastas & BIOS.',
        ),
      ),
    );
  }

  Future<void> _launchGame(
    GameItem game,
    int selectedDiscIndex,
    int? selectedSaveSlot,
  ) async {
    final brand = ConsoleBranding.of(game.coreId);

    final standaloneExe = widget.standaloneExes[game.coreId];
    if (standaloneExe != null &&
        standaloneExe.isNotEmpty &&
        game.romPath != null) {
      final ok =
          NativeBridge.instance.launchStandalone(standaloneExe, game.romPath!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              ok
                  ? 'Abrindo "${game.title}" no launcher ${brand.deviceName}...'
                  : 'Não foi possível abrir o executável configurado em Ajustes.',
            ),
          ),
        );
      }
      return;
    }

    if (!widget.readyCoreIds.contains(game.coreId)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Baixando motor ${brand.deviceCode} (${brand.deviceName}) em segundo plano...',
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      }
      final ok = await widget.onEnsureCoreReady(game.coreId, game.system);
      if (!ok && mounted && game.romPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Falha ao baixar o motor de ${brand.deviceName}. Verifique a conexão e tente novamente.',
            ),
          ),
        );
        return;
      }
    }

    if (!mounted) return;
    final discSuffix =
        game.discs.length > 1 ? ' (${game.discs[selectedDiscIndex]})' : '';
    final corePath = game.romPath != null
        ? NativeBridge.instance.coreBinaryPath(game.coreId)
        : null;

    final elapsedSeconds = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          gameTitle: '${game.title}$discSuffix',
          system: game.system,
          coreId: game.coreId,
          corePath: corePath,
          romPath: game.romPath,
          discs: game.discs,
        ),
      ),
    );
    if (elapsedSeconds != null && elapsedSeconds > 0) {
      widget.onSessionFinished?.call(game.id, elapsedSeconds);
    }
  }

  void _openDetails(GameItem game) {
    final brand = ConsoleBranding.of(game.coreId);
    final coreReady = widget.readyCoreIds.contains(game.coreId);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (_) => GameDetailSheet(
        title: game.title,
        system: '${brand.deviceCode} • ${brand.deviceName}',
        rawSystem: game.system,
        coreId: game.coreId,
        coreName: coreReady
            ? '${game.coreName} (pronto)'
            : '${game.coreName} (automático ao jogar)',
        romPath: game.romPath,
        discs: game.discs,
        onPlay: (discIdx, slot) => _launchGame(game, discIdx, slot),
      ),
    );
  }

  void _openGameMenu(GameItem game) {
    final brand = ConsoleBranding.of(game.coreId);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            Spacing.md,
            Spacing.lg,
            Spacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ConsoleLogo(brand: brand, size: 32),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          game.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.title.copyWith(fontSize: 15),
                        ),
                        Text(
                          brand.deviceName,
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              const Divider(height: 1, color: AppColors.borderSubtle),
              const SizedBox(height: Spacing.xs),
              ListTile(
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.accent,
                ),
                title: const Text('Detalhes & Saves'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _openDetails(game);
                },
              ),
              ListTile(
                leading: Icon(
                  game.favorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: AppColors.warning,
                ),
                title: Text(game.favorite ? 'Desfavoritar' : 'Favoritar'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  widget.onToggleFavorite?.call(game.id);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.image_outlined,
                  color: AppColors.text,
                ),
                title: const Text('Alterar capa manualmente'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  widget.onPickCustomCover?.call(game.id);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.danger,
                ),
                title: const Text(
                  'Remover da biblioteca',
                  style: TextStyle(color: AppColors.danger),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  widget.onRemoveGame?.call(game.id);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    final activeCategory =
        tabs.contains(widget.selectedCategory) ? widget.selectedCategory : 'Todos';

    final q = widget.searchQuery.trim().toLowerCase();
    final filtered = widget.games.where((g) {
      final matchesCat =
          activeCategory == 'Todos' || g.shortSystem == activeCategory;
      final matchesQuery = q.isEmpty ||
          g.title.toLowerCase().contains(q) ||
          g.system.toLowerCase().contains(q) ||
          g.shortSystem.toLowerCase().contains(q) ||
          g.genre.toLowerCase().contains(q);
      return matchesCat && matchesQuery;
    }).toList();

    final selectedGame = filtered.cast<GameItem?>().firstWhere(
          (g) => g?.id == _selectedGameId,
          orElse: () => filtered.isNotEmpty ? filtered.first : null,
        );

    final recentGames = widget.games.take(10).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.lg,
        Spacing.xl,
        Spacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (selectedGame != null) ...[
            HeroBanner(
              game: selectedGame,
              onPlay: () => _launchGame(selectedGame, 0, null),
              onDetails: () => _openDetails(selectedGame),
              onToggleFavorite: () =>
                  widget.onToggleFavorite?.call(selectedGame.id),
              showControllerHints: widget.controllerConnected,
            ),
            const SizedBox(height: Spacing.xl),
          ],

          if (recentGames.isNotEmpty) ...[
            Row(
              children: [
                const Icon(
                  Icons.history_rounded,
                  size: 18,
                  color: AppColors.accent,
                ),
                const SizedBox(width: Spacing.sm),
                Text(
                  'Jogados Recentemente',
                  style: AppTypography.title.copyWith(fontSize: 15.5),
                ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            SizedBox(
              height: 224,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: recentGames.length,
                separatorBuilder: (_, __) => const SizedBox(width: Spacing.md + 2),
                itemBuilder: (_, i) {
                  final g = recentGames[i];
                  return SizedBox(
                    width: 164,
                    child: GameCard(
                      game: g,
                      selected: selectedGame?.id == g.id,
                      onTap: () {
                        setState(() => _selectedGameId = g.id);
                        widget.onSelectedGameChanged?.call(g);
                      },
                      onDoubleTap: () => _launchGame(g, 0, null),
                      onMenuTap: () => _openGameMenu(g),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: Spacing.xl),
          ],

          // Sua Biblioteca + System Tabs dinâmicos
          SystemTabs(
            tabs: tabs,
            selectedTab: activeCategory,
            onSelect: widget.onCategoryChanged,
            showControllerHints: widget.controllerConnected,
          ),
          const SizedBox(height: Spacing.md + 2),

          // Game Grid / List / Empty State
          GameGrid(
            games: filtered,
            selectedGameId: selectedGame?.id,
            isGridView: widget.isGridView,
            hasAnyGames: widget.games.isNotEmpty,
            onAddGame: _handleAddGameCta,
            onSelect: (g) {
              setState(() => _selectedGameId = g.id);
              widget.onSelectedGameChanged?.call(g);
            },
            onLaunch: (g) => _launchGame(g, 0, null),
            onDetails: _openGameMenu,
          ),
        ],
      ),
    );
  }
}
