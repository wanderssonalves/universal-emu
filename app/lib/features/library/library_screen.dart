import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/bridge/android_external_launcher.dart';
import '../../core/bridge/native_bridge.dart';
import '../../core/cloud/cloud_sync_service.dart';
import '../../core/controllers/external_session_tracker.dart';
import '../../core/models/game_item.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/cloud/cloud_conflict_dialog.dart';
import '../../core/widgets/cloud/cloud_status_sheet.dart';
import '../../l10n/app_localizations.dart';
import '../player/player_screen.dart';
import 'game_detail_screen.dart';
import 'widgets/game_card.dart';
import 'widgets/library_sheets.dart';
import 'widgets/standalone_loading_screen.dart';

export '../../core/models/game_item.dart';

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

  static Future<void> launchGame(
    BuildContext context, {
    required GameItem game,
    required Map<String, String> standaloneExes,
    required Set<String> readyCoreIds,
    required Future<bool> Function(String coreId, String system) onEnsureCoreReady,
    void Function(String gameId, int elapsedSeconds)? onSessionFinished,
    int selectedDiscIndex = 0,
    int? selectedSaveSlot,
    bool skipPreLaunchSync = false,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final brand = ConsoleBranding.of(game.coreId);
    final gameStem = CloudSyncHooksExtension.extractGameStem(
      game.romPath,
      fallbackTitle: game.title,
    );

    if (!skipPreLaunchSync && game.romPath != null) {
      final preSync = await CloudSyncService.instance.syncBeforeGameLaunch(
        coreId: game.coreId,
        gameStem: gameStem,
        gameTitle: game.title,
        timeout: const Duration(seconds: 3),
      );
      if (preSync.hasConflict && context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => CloudConflictDialog(
            service: CloudSyncService.instance,
            filterRelativePaths:
                preSync.gameConflicts.map((c) => c.relativePath).toSet(),
          ),
        );
      }
    }

    if (!kIsWeb && Platform.isAndroid) {
      final isExternalCore =
          AndroidExternalLauncher.externalCoreIds.contains(game.coreId);
      final isOptionalPs2 =
          AndroidExternalLauncher.optionalExternalCoreIds.contains(game.coreId);

      if (isExternalCore || isOptionalPs2) {
        final preferredPackages =
            await AndroidExternalLauncher.loadPreferredPackages();
        final customPackages =
            await AndroidExternalLauncher.loadCustomPackages();
        final detected = await AndroidExternalLauncher.detect(
          customPackages: customPackages,
        );
        final forCore = detected
            .where((e) => e.coreId == game.coreId)
            .toList(growable: false);
        final installed =
            forCore.where((e) => e.installed).toList(growable: false);
        final preferredPkg = preferredPackages[game.coreId];

        ExternalEmulatorInfo? chosen;
        if (preferredPkg != null && preferredPkg.isNotEmpty) {
          for (final app in installed) {
            if (app.packageName == preferredPkg) {
              chosen = app;
              break;
            }
          }
        }
        if (chosen == null && isExternalCore && installed.isNotEmpty) {
          chosen = installed.first;
        }

        if (chosen != null) {
          ExternalSessionTracker.instance.beginSession(
            game.id,
            onFinished: (gameId, elapsed) {
              onSessionFinished?.call(gameId, elapsed);
              unawaited(
                CloudSyncService.instance.syncAfterGameSaveOrExit(
                  coreId: game.coreId,
                  gameStem: gameStem,
                  gameTitle: game.title,
                ),
              );
            },
          );
          final result = await AndroidExternalLauncher.launch(
            packageName: chosen.packageName,
            coreId: game.coreId,
            romPath: game.romPath,
          );
          if (!result.launched) {
            ExternalSessionTracker.instance.cancelSession();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    result.error ??
                        'Não foi possível abrir ${chosen.displayName}.',
                  ),
                ),
              );
            }
          } else if (result.mode == 'app_home' && context.mounted) {
            final l10n = AppLocalizations.of(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(
                  l10n?.externalLauncherAppHomeFallback ??
                      '${chosen.displayName} aberto diretamente. Selecione o jogo dentro do emulador se necessário.',
                ),
              ),
            );
          }
          return;
        }

        if (isExternalCore) {
          if (context.mounted) {
            final candidates = forCore.isNotEmpty
                ? forCore
                : AndroidExternalLauncher.catalogDefaults()
                    .where((e) => e.coreId == game.coreId)
                    .toList(growable: false);
            await showInstallExternalEmulatorSheet(
              context,
              brand: brand,
              emulators: candidates,
            );
          }
          return;
        }
      }
    }

    final standaloneExe = standaloneExes[game.coreId];
    if (standaloneExe != null &&
        standaloneExe.isNotEmpty &&
        game.romPath != null) {
      if (context.mounted) {
        final elapsedSeconds = await Navigator.of(context).push<int>(
          PageRouteBuilder<int>(
            opaque: true,
            transitionDuration: const Duration(milliseconds: 180),
            pageBuilder: (_, __, ___) => StandaloneLoadingScreen(
              game: game,
              brand: brand,
              exePath: standaloneExe,
              romPath: game.romPath!,
            ),
          ),
        );
        if (elapsedSeconds != null && elapsedSeconds > 0) {
          onSessionFinished?.call(game.id, elapsedSeconds);
        }
        unawaited(
          CloudSyncService.instance.syncAfterGameSaveOrExit(
            coreId: game.coreId,
            gameStem: gameStem,
            gameTitle: game.title,
          ),
        );
      }
      return;
    }

    if (!readyCoreIds.contains(game.coreId)) {
      if (context.mounted) {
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
      final ok = await onEnsureCoreReady(game.coreId, game.system);
      if (!ok && context.mounted && game.romPath != null) {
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

    if (!context.mounted) return;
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
      onSessionFinished?.call(game.id, elapsedSeconds);
    }
  }

  static void openDetails(
    BuildContext context, {
    required GameItem game,
    required Map<String, String> standaloneExes,
    required Set<String> readyCoreIds,
    required Future<bool> Function(String coreId, String system) onEnsureCoreReady,
    void Function(String gameId, int elapsedSeconds)? onSessionFinished,
    VoidCallback? onToggleFavorite,
    VoidCallback? onPickCustomCover,
    VoidCallback? onRemoveGame,
  }) {
    final coreReady = readyCoreIds.contains(game.coreId);
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: Motion.medium,
        reverseTransitionDuration: Motion.fast,
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: GameDetailScreen(
            game: game,
            coreReady: coreReady,
            onPlay: (discIdx, slot) => launchGame(
              context,
              game: game,
              standaloneExes: standaloneExes,
              readyCoreIds: readyCoreIds,
              onEnsureCoreReady: onEnsureCoreReady,
              onSessionFinished: onSessionFinished,
              selectedDiscIndex: discIdx,
              selectedSaveSlot: slot,
              skipPreLaunchSync: true,
            ),
            onToggleFavorite: onToggleFavorite,
            onPickCustomCover: onPickCustomCover,
            onRemoveGame: onRemoveGame,
          ),
        ),
      ),
    );
  }

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String? _selectedGameId;
  LibraryViewStyle _viewStyle = LibraryViewStyle.tiledGrid;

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
  ) {
    return LibraryScreen.launchGame(
      context,
      game: game,
      standaloneExes: widget.standaloneExes,
      readyCoreIds: widget.readyCoreIds,
      onEnsureCoreReady: widget.onEnsureCoreReady,
      onSessionFinished: widget.onSessionFinished,
      selectedDiscIndex: selectedDiscIndex,
      selectedSaveSlot: selectedSaveSlot,
    );
  }

  void _openDetails(GameItem game) {
    LibraryScreen.openDetails(
      context,
      game: game,
      standaloneExes: widget.standaloneExes,
      readyCoreIds: widget.readyCoreIds,
      onEnsureCoreReady: widget.onEnsureCoreReady,
      onSessionFinished: widget.onSessionFinished,
      onToggleFavorite: () => widget.onToggleFavorite?.call(game.id),
      onPickCustomCover: () => widget.onPickCustomCover?.call(game.id),
      onRemoveGame: () => widget.onRemoveGame?.call(game.id),
    );
  }

  void _openGameMenu(GameItem game) {
    showGameActionsSheet(
      context,
      game: game,
      onOpenDetails: () => _openDetails(game),
      onToggleFavorite: () => widget.onToggleFavorite?.call(game.id),
      onPickCustomCover: () => widget.onPickCustomCover?.call(game.id),
      onRemoveGame: () => widget.onRemoveGame?.call(game.id),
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

    return RefreshIndicator(
      color: AppColors.accent,
      backgroundColor: AppColors.surface,
      onRefresh: () => triggerPullToRefreshCloudSync(context),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          Spacing.xl,
          Spacing.md,
          Spacing.xl,
          Spacing.xl,
        ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Abas de console dinâmicas + seletor de grade quadriculada / grande / lista
          SystemTabs(
            tabs: tabs,
            selectedTab: activeCategory,
            onSelect: widget.onCategoryChanged,
            showControllerHints: widget.controllerConnected,
            trailing: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: Radii.smAll,
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ViewModeIcon(
                    tooltip: 'Grade quadriculada (6×)',
                    icon: Icons.grid_on_rounded,
                    selected: _viewStyle == LibraryViewStyle.tiledGrid,
                    onTap: () =>
                        setState(() => _viewStyle = LibraryViewStyle.tiledGrid),
                  ),
                  _ViewModeIcon(
                    tooltip: 'Grade grande',
                    icon: Icons.grid_view_rounded,
                    selected: _viewStyle == LibraryViewStyle.largeGrid,
                    onTap: () =>
                        setState(() => _viewStyle = LibraryViewStyle.largeGrid),
                  ),
                  _ViewModeIcon(
                    tooltip: 'Lista',
                    icon: Icons.view_list_rounded,
                    selected: _viewStyle == LibraryViewStyle.list,
                    onTap: () =>
                        setState(() => _viewStyle = LibraryViewStyle.list),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.lg),

          // Grade limpa 2:3 / Lista / Estado vazio
          GameGrid(
            games: filtered,
            selectedGameId: selectedGame?.id,
            isGridView: widget.isGridView,
            viewStyle: _viewStyle,
            hasAnyGames: widget.games.isNotEmpty,
            onAddGame: _handleAddGameCta,
            onSelect: (g) {
              setState(() => _selectedGameId = g.id);
              widget.onSelectedGameChanged?.call(g);
              _openDetails(g);
            },
            onLaunch: (g) => _launchGame(g, 0, null),
            onDetails: _openGameMenu,
          ),
        ],
      ),
      ),
    );
  }
}

class _ViewModeIcon extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ViewModeIcon({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: Radii.xsAll,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceAlt : Colors.transparent,
            borderRadius: Radii.xsAll,
          ),
          child: Icon(
            icon,
            size: 16,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}
