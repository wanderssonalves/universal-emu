import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/android_external_launcher.dart';
import '../../core/bridge/native_bridge.dart';
import '../../core/controllers/external_session_tracker.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../player/player_screen.dart';
import 'game_detail_screen.dart';
import 'widgets/game_card.dart';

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
      case 'ue_switch':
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
      'ryujinx' => 'ue_switch',
      _ => savedId,
    };
    final brand = ConsoleBranding.of(coreId);
    return GameItem(
      id: (m['id'] as String?) ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      title: (m['title'] as String?) ?? 'Jogo',
      system: (m['system'] as String?) ?? brand.deviceName,
      coreId: coreId,
      coreName: savedId == 'ryujinx'
          ? 'Ryujinx (Launcher externo)'
          : (m['coreName'] as String? ?? coreId).replaceFirst(' (Launcher)', ''),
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

  static Future<void> launchGame(
    BuildContext context, {
    required GameItem game,
    required Map<String, String> standaloneExes,
    required Set<String> readyCoreIds,
    required Future<bool> Function(String coreId, String system) onEnsureCoreReady,
    void Function(String gameId, int elapsedSeconds)? onSessionFinished,
    int selectedDiscIndex = 0,
    int? selectedSaveSlot,
  }) async {
    final brand = ConsoleBranding.of(game.coreId);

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
            onFinished: onSessionFinished,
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
            await _showInstallExternalEmulatorSheet(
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
            pageBuilder: (_, __, ___) => _StandaloneLoadingScreen(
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

  static Future<void> _showInstallExternalEmulatorSheet(
    BuildContext context, {
    required ConsoleBrand brand,
    required List<ExternalEmulatorInfo> emulators,
  }) async {
    final l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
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
                  ConsoleLogo(brand: brand, size: 36),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n?.externalLauncherInstallSheetTitle ??
                              'Emulador Android necessário',
                          style: AppTypography.title.copyWith(
                            fontSize: 15,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          brand.deviceName,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                l10n?.externalLauncherInstallSheetSubtitle ??
                    'Instale um dos emuladores oficiais abaixo para abrir este jogo diretamente pelo Universal_Emu.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: Spacing.md),
              const Divider(height: 1, color: AppColors.borderSubtle),
              const SizedBox(height: Spacing.xs),
              for (final emu in emulators)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.open_in_new_rounded,
                    color: AppColors.accent,
                  ),
                  title: Text(
                    emu.displayName,
                    style: AppTypography.title.copyWith(
                      fontSize: 14,
                      color: AppColors.text,
                    ),
                  ),
                  subtitle: Text(
                    emu.packageName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      AndroidExternalLauncher.openOfficialUrl(emu.officialUrl);
                    },
                    child: Text(
                      l10n?.externalLauncherDownloadOfficial ??
                          'Baixar no GitHub/Site Oficial',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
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

    return SingleChildScrollView(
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

/// Tela de carregamento em tela cheia sobreposta durante o boot de jogos pesados,
/// ocultando a interface inicial do emulador até o jogo assumir a tela cheia.
class _StandaloneLoadingScreen extends StatefulWidget {
  final GameItem game;
  final ConsoleBrand brand;
  final String exePath;
  final String romPath;

  const _StandaloneLoadingScreen({
    required this.game,
    required this.brand,
    required this.exePath,
    required this.romPath,
  });

  @override
  State<_StandaloneLoadingScreen> createState() =>
      _StandaloneLoadingScreenState();
}

class _StandaloneLoadingScreenState extends State<_StandaloneLoadingScreen> {
  static const MethodChannel _windowChannel =
      MethodChannel('universal_emu/window');
  Timer? _autoDismissTimer;
  Timer? _releaseTopTimer;
  Timer? _sessionPollTimer;
  DateTime? _startedAt;
  bool _sawActiveSession = false;
  String _status = 'Iniciando jogo...';
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _restoreWindowFocus() async {
    try {
      await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', true);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', false);
    } catch (_) {}
  }

  Future<void> _boot() async {
    try {
      await _windowChannel.invokeMethod<bool>('setFullscreen', true);
      await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', true);
    } catch (_) {}

    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;

    final ok = NativeBridge.instance
        .launchStandalone(widget.exePath, widget.romPath);
    if (!mounted) return;

    if (!ok) {
      try {
        await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', false);
      } catch (_) {}
      setState(() {
        _failed = true;
        _status = 'Não foi possível iniciar este jogo.';
      });
      return;
    }

    _startedAt = DateTime.now();
    setState(() => _status = 'Carregando shaders e entrando em tela cheia...');

    _releaseTopTimer = Timer(const Duration(seconds: 3), () async {
      try {
        await _windowChannel.invokeMethod<bool>('setAlwaysOnTop', false);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _status =
              'Em execução • Segure Select + Start por 2s ou feche o emulador para voltar';
        });
      }
    });

    final initialPoll = NativeBridge.instance.pollStandaloneSession();
    if (initialPoll.status == -1) {
      // Fallback caso bridge.dll ainda não exponha emu_poll_standalone_session.
      _autoDismissTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) Navigator.of(context).pop(0);
      });
      return;
    }

    _sawActiveSession = initialPoll.status == 1;
    _sessionPollTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) async {
        if (!mounted) return;
        final poll = NativeBridge.instance.pollStandaloneSession();
        if (poll.status == 1) {
          _sawActiveSession = true;
          return;
        }
        if (poll.status == 0 || (_sawActiveSession && poll.status == -1)) {
          _sessionPollTimer?.cancel();
          _releaseTopTimer?.cancel();
          final fallbackElapsed = _startedAt != null
              ? DateTime.now().difference(_startedAt!).inSeconds
              : 0;
          final elapsed =
              poll.elapsedSeconds > 0 ? poll.elapsedSeconds : fallbackElapsed;
          await _restoreWindowFocus();
          if (mounted) {
            Navigator.of(context).pop(elapsed);
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _releaseTopTimer?.cancel();
    _sessionPollTimer?.cancel();
    _windowChannel
        .invokeMethod<bool>('setAlwaysOnTop', false)
        .catchError((_) => false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cover = widget.game.coverPath;
    final hasCover = !kIsWeb && cover != null && cover.isNotEmpty && File(cover).existsSync();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (hasCover)
            Opacity(
              opacity: 0.16,
              child: Image.file(
                File(cover),
                fit: BoxFit.cover,
              ),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 0.9,
                colors: [
                  AppColors.bg.withValues(alpha: 0.55),
                  AppColors.bg.withValues(alpha: 0.96),
                ],
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasCover)
                  ClipRRect(
                    borderRadius: Radii.mdAll,
                    child: Image.file(
                      File(cover),
                      width: 170,
                      height: 230,
                      fit: BoxFit.cover,
                    ),
                  )
                else
                  ConsoleLogo(brand: widget.brand, size: 84, showCode: true),
                const SizedBox(height: Spacing.xl),
                Text(
                  widget.game.title,
                  textAlign: TextAlign.center,
                  style: AppTypography.h2.copyWith(
                    color: AppColors.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  widget.brand.deviceName,
                  style: AppTypography.mono.copyWith(
                    fontSize: 12,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                if (!_failed) ...[
                  const SizedBox(
                    width: 240,
                    child: LinearProgressIndicator(
                      color: AppColors.accent,
                      backgroundColor: AppColors.surfaceAlt,
                      minHeight: 4,
                    ),
                  ),
                  const SizedBox(height: Spacing.md),
                ],
                Text(
                  _status,
                  style: AppTypography.caption.copyWith(
                    color: _failed ? AppColors.danger : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(_failed ? 'Voltar' : 'Ocultar tela de carregamento'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
