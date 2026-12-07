import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/theme/console_branding.dart';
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
    this.accent = const Color(0xFF008CFF),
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
      favorite: favorite,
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
    final coreId = (m['coreId'] as String?) ?? 'mgba';
    final brand = ConsoleBranding.of(coreId);
    return GameItem(
      id: (m['id'] as String?) ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      title: (m['title'] as String?) ?? 'Jogo',
      system: (m['system'] as String?) ?? brand.deviceName,
      coreId: coreId,
      coreName: (m['coreName'] as String?) ?? coreId,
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
  });

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  static const List<String> _defaultTabs = [
    'Todos',
    'GBA',
    'SNES',
    'N64',
    'PS1',
    'NDS',
  ];

  String? _selectedGameId;

  List<String> get _tabs {
    final set = <String>{..._defaultTabs};
    for (final g in widget.games) {
      set.add(g.shortSystem);
    }
    return set.toList();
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
              'Falha ao baixar o motor de ${brand.deviceName}. Para consoles modernos, configure o .exe em Ajustes.',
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
      builder: (_) => GameDetailSheet(
        title: game.title,
        system: '${brand.deviceCode} • ${brand.deviceName}',
        coreName: coreReady
            ? '${game.coreName} (pronto)'
            : '${game.coreName} (automático ao jogar)',
        discs: game.discs,
        onPlay: (discIdx, slot) => _launchGame(game, discIdx, slot),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.searchQuery.trim().toLowerCase();
    final filtered = widget.games.where((g) {
      final matchesCat = widget.selectedCategory == 'Todos' ||
          g.shortSystem == widget.selectedCategory;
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

    final isWide = MediaQuery.sizeOf(context).width >= 980;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: 70% Hero Banner + 30% Continuar Jogando
          if (selectedGame != null) ...[
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 7,
                    child: HeroBanner(
                      game: selectedGame,
                      onPlay: () => _launchGame(selectedGame, 0, null),
                      onDetails: () => _openDetails(selectedGame),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    flex: 3,
                    child: ContinuePlaying(
                      games: widget.games,
                      onPlay: (g) => _launchGame(g, 0, null),
                      onSelect: (g) => setState(() => _selectedGameId = g.id),
                    ),
                  ),
                ],
              )
            else
              Column(
                children: [
                  HeroBanner(
                    game: selectedGame,
                    onPlay: () => _launchGame(selectedGame, 0, null),
                    onDetails: () => _openDetails(selectedGame),
                  ),
                  const SizedBox(height: 16),
                  ContinuePlaying(
                    games: widget.games,
                    onPlay: (g) => _launchGame(g, 0, null),
                    onSelect: (g) => setState(() => _selectedGameId = g.id),
                  ),
                ],
              ),
            const SizedBox(height: 20),
          ],

          // Sua Biblioteca + System Tabs (L1 / Todos / GBA / SNES / N64 / PS1 / NDS / R1)
          SystemTabs(
            tabs: _tabs,
            selectedTab: widget.selectedCategory,
            onSelect: widget.onCategoryChanged,
          ),
          const SizedBox(height: 14),

          // Game Grid / List
          GameGrid(
            games: filtered,
            selectedGameId: selectedGame?.id,
            isGridView: widget.isGridView,
            onSelect: (g) => setState(() => _selectedGameId = g.id),
            onLaunch: (g) => _launchGame(g, 0, null),
            onDetails: _openDetails,
          ),
        ],
      ),
    );
  }
}
