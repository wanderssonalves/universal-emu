import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../player/player_screen.dart';
import 'game_detail_sheet.dart';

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
    this.accent = const Color(0xFF3B82F6),
    this.favorite = false,
  });

  String get playTime {
    if (playSeconds <= 0) return romPath != null ? 'Novo jogo' : 'Guia Rápido';
    final mins = playSeconds ~/ 60;
    if (mins < 60) return '${mins.clamp(1, 59)}m jogados';
    final h = mins ~/ 60;
    final rem = mins % 60;
    return '${h}h ${rem}m';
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
      id: (m['id'] as String?) ?? DateTime.now().millisecondsSinceEpoch.toString(),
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

/// HUD principal estilo Steam / Epic Games / Roblox com identidade visual própria
/// (logo exclusiva, código e paleta de cor) para cada aparelho emulado.
class LibraryScreen extends StatefulWidget {
  final List<GameItem> games;
  final Set<String> readyCoreIds;
  final Map<String, String> standaloneExes;
  final Future<bool> Function(String coreId, String systemName) onEnsureCoreReady;
  final void Function(String gameId, int addedSeconds)? onSessionFinished;
  final VoidCallback onAddGame;

  const LibraryScreen({
    super.key,
    required this.games,
    required this.readyCoreIds,
    this.standaloneExes = const <String, String>{},
    required this.onEnsureCoreReady,
    this.onSessionFinished,
    required this.onAddGame,
  });

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _query = '';
  String? _selectedSystem;

  Future<void> _launchGame(
    GameItem game,
    int selectedDiscIndex,
    int? selectedSaveSlot,
  ) async {
    final brand = ConsoleBranding.of(game.coreId);

    // Modo Launcher para consoles modernos (Switch, PS3, Wii U, Vita)
    final standaloneExe = widget.standaloneExes[game.coreId];
    if (standaloneExe != null && standaloneExe.isNotEmpty && game.romPath != null) {
      final ok = NativeBridge.instance.launchStandalone(standaloneExe, game.romPath!);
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
              'Falha ao baixar o motor de ${brand.deviceName}. Para consoles modernos, configure o .exe em Ajustes → Modo Launcher.',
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
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 800;
    final columns = width >= 1300
        ? 6
        : width >= 960
            ? 4
            : width >= 640
                ? 3
                : 2;

    final systems = widget.games.map((g) => g.system).toSet().toList()..sort();
    final filtered = widget.games.where((g) {
      final brand = ConsoleBranding.of(g.coreId);
      final matchesSystem =
          _selectedSystem == null || g.system == _selectedSystem;
      final matchesQuery = _query.isEmpty ||
          g.title.toLowerCase().contains(_query) ||
          g.system.toLowerCase().contains(_query) ||
          brand.deviceCode.toLowerCase().contains(_query) ||
          g.genre.toLowerCase().contains(_query);
      return matchesSystem && matchesQuery;
    }).toList();

    final featured = filtered.isNotEmpty ? filtered.first : null;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Buscar jogos, gêneros ou consoles...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      filled: true,
                      fillColor: AppTheme.surface,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                    ),
                    onChanged: (v) =>
                        setState(() => _query = v.trim().toLowerCase()),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: widget.onAddGame,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(isDesktop ? 'Adicionar Jogo' : 'Novo'),
                ),
                if (isDesktop) ...[
                  const SizedBox(width: 12),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.sports_esports,
                            size: 16, color: AppTheme.playGreen),
                        SizedBox(width: 6),
                        Text('Pronto para jogar',
                            style:
                                TextStyle(fontSize: 12, color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        if (featured != null && _query.isEmpty && _selectedSystem == null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: _HeroSpotlight(
                game: featured,
                isDesktop: isDesktop,
                onPlay: () => _launchGame(featured, 0, null),
                onDetails: () => _openDetails(featured),
              ),
            ),
          ),

        if (widget.games.length > 1 && _query.isEmpty && _selectedSystem == null)
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: Text(
                    'Continuar Jogando',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                SizedBox(
                  height: 128,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: widget.games.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final game = widget.games[index];
                      return _ContinueCard(
                        game: game,
                        onTap: () => _launchGame(game, 0, null),
                        onDetails: () => _openDetails(game),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),

        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(
                  'Sua Biblioteca (${filtered.length})',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (systems.isNotEmpty)
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: const Text('Todos'),
                          selected: _selectedSystem == null,
                          onSelected: (_) =>
                              setState(() => _selectedSystem = null),
                        ),
                      ),
                      for (final sys in systems)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(sys),
                            selected: _selectedSystem == sys,
                            onSelected: (_) =>
                                setState(() => _selectedSystem = sys),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        if (filtered.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Text(
                'Nenhum jogo encontrado.\nClique em "Adicionar Jogo" para montar sua coleção.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.70,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final game = filtered[index];
                  return _GameCoverCard(
                    game: game,
                    onTap: () => _openDetails(game),
                    onQuickPlay: () => _launchGame(game, 0, null),
                  );
                },
                childCount: filtered.length,
              ),
            ),
          ),
      ],
    );
  }
}

class _HeroSpotlight extends StatelessWidget {
  final GameItem game;
  final bool isDesktop;
  final VoidCallback onPlay;
  final VoidCallback onDetails;

  const _HeroSpotlight({
    required this.game,
    required this.isDesktop,
    required this.onPlay,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(game.coreId);

    return Container(
      height: isDesktop ? 235 : 210,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: brand.primary.withValues(alpha: 0.5)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            brand.primary.withValues(alpha: 0.42),
            brand.secondary.withValues(alpha: 0.25),
            AppTheme.surface,
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 28,
            top: 0,
            bottom: 0,
            child: Center(
              child: Opacity(
                opacity: isDesktop ? 0.9 : 0.25,
                child: ConsoleLogo(
                  brand: brand,
                  size: isDesktop ? 116 : 84,
                  showCode: isDesktop,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: brand.primary.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    '${brand.deviceCode} • ${brand.deviceName.toUpperCase()}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  game.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isDesktop ? 28 : 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${game.genre} • ${game.playTime} • ${game.discs.length > 1 ? "${game.discs.length} Discos" : "Pronto para iniciar"}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.playGreen,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                      ),
                      onPressed: onPlay,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text(
                        'JOGAR AGORA',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: onDetails,
                      icon: const Icon(Icons.info_outline, size: 18),
                      label: const Text('Detalhes & Saves'),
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
}

class _ContinueCard extends StatelessWidget {
  final GameItem game;
  final VoidCallback onTap;
  final VoidCallback onDetails;

  const _ContinueCard({
    required this.game,
    required this.onTap,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(game.coreId);

    return SizedBox(
      width: 272,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 88,
                height: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      brand.primary.withValues(alpha: 0.35),
                      AppTheme.surfaceElevated,
                    ],
                  ),
                ),
                alignment: Alignment.center,
                child: ConsoleLogo(brand: brand, size: 46, showCode: true),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        game.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        brand.deviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: brand.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            game.playTime,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.white54),
                          ),
                          InkWell(
                            onTap: onDetails,
                            child: const Icon(Icons.more_horiz,
                                size: 18, color: Colors.white54),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameCoverCard extends StatelessWidget {
  final GameItem game;
  final VoidCallback onTap;
  final VoidCallback onQuickPlay;

  const _GameCoverCard({
    required this.game,
    required this.onTap,
    required this.onQuickPlay,
  });

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(game.coreId);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!kIsWeb &&
                      game.coverPath != null &&
                      File(game.coverPath!).existsSync())
                    Image.file(
                      File(game.coverPath!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(
                        child: ConsoleLogo(brand: brand, size: 64, showCode: true),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            brand.primary.withValues(alpha: 0.32),
                            brand.secondary.withValues(alpha: 0.16),
                            AppTheme.surfaceElevated,
                          ],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: ConsoleLogo(brand: brand, size: 64, showCode: true),
                    ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: brand.primary.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Text(
                        brand.deviceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Material(
                      color: AppTheme.playGreen,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onQuickPlay,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.play_arrow,
                              size: 18, color: Colors.black),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    game.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${game.genre} • ${game.playTime}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
