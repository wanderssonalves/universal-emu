import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../player/player_screen.dart';
import 'game_detail_sheet.dart';

class GameItem {
  final String id;
  final String title;
  final String system;
  final String coreId;
  final String coreName;
  final String genre;
  final String playTime;
  final List<String> discs;
  final Color accent;
  final bool favorite;

  const GameItem({
    required this.id,
    required this.title,
    required this.system,
    required this.coreId,
    required this.coreName,
    this.genre = 'Clássico',
    this.playTime = '0h jogadas',
    this.discs = const <String>['Disco 1'],
    this.accent = const Color(0xFF3B82F6),
    this.favorite = false,
  });
}

/// HUD principal estilo Steam / Epic Games / Roblox:
/// Top bar de busca, Hero Banner em destaque, carrossel "Continuar Jogando" e grid de capas.
class LibraryScreen extends StatefulWidget {
  final List<GameItem> games;
  final Set<String> readyCoreIds;
  final Future<void> Function(String coreId, String systemName) onEnsureCoreReady;
  final VoidCallback onAddGame;

  const LibraryScreen({
    super.key,
    required this.games,
    required this.readyCoreIds,
    required this.onEnsureCoreReady,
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
    if (!widget.readyCoreIds.contains(game.coreId)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Preparando motor de ${game.system} em segundo plano...'),
            duration: const Duration(milliseconds: 900),
          ),
        );
      }
      await widget.onEnsureCoreReady(game.coreId, game.system);
    }

    if (!mounted) return;
    final discSuffix =
        game.discs.length > 1 ? ' (${game.discs[selectedDiscIndex]})' : '';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(gameTitle: '${game.title}$discSuffix'),
      ),
    );
  }

  void _openDetails(GameItem game) {
    final coreReady = widget.readyCoreIds.contains(game.coreId);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => GameDetailSheet(
        title: game.title,
        system: game.system,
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
      final matchesSystem =
          _selectedSystem == null || g.system == _selectedSystem;
      final matchesQuery = _query.isEmpty ||
          g.title.toLowerCase().contains(_query) ||
          g.system.toLowerCase().contains(_query) ||
          g.genre.toLowerCase().contains(_query);
      return matchesSystem && matchesQuery;
    }).toList();

    final featured = filtered.isNotEmpty ? filtered.first : null;

    return CustomScrollView(
      slivers: [
        // HUD Top Bar estilo Epic / Steam / Roblox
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

        // Hero Spotlight Banner estilo Steam / Epic Games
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

        // Carrossel horizontal "Continuar Jogando" estilo Roblox / Steam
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

        // Filtros rápidos por console
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Sua Biblioteca (${filtered.length})',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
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

        // Grid de Capas estilo Epic / Steam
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
    return Container(
      height: isDesktop ? 230 : 200,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: game.accent.withValues(alpha: 0.45)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            game.accent.withValues(alpha: 0.42),
            AppTheme.surfaceElevated,
            AppTheme.surface,
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -20,
            bottom: -20,
            child: Icon(
              Icons.sports_esports,
              size: isDesktop ? 210 : 140,
              color: Colors.white.withValues(alpha: 0.06),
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
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    'EM DESTAQUE • ${game.system.toUpperCase()}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Colors.white70,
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
    return SizedBox(
      width: 260,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 84,
                height: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      game.accent.withValues(alpha: 0.55),
                      AppTheme.surfaceElevated,
                    ],
                  ),
                ),
                child: const Icon(Icons.play_circle_fill,
                    size: 36, color: Colors.white70),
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
                        game.system,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: Colors.white60),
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
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          game.accent.withValues(alpha: 0.45),
                          AppTheme.surfaceElevated,
                        ],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.sports_esports_rounded,
                      size: 48,
                      color: Colors.white38,
                    ),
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
                      ),
                      child: Text(
                        game.system,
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
