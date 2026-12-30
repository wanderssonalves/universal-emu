import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/cloud/cloud_sync_service.dart';
import '../../core/cloud/game_save_porter.dart';
import '../../core/controllers/gamepad_navigation_controller.dart';
import '../../core/profile/player_profile.dart';
import '../../core/settings/per_game_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/cloud/cloud_conflict_dialog.dart';
import '../../core/widgets/cloud/cloud_status_sheet.dart';
import '../../core/widgets/cloud/cloud_sync_formatters.dart';
import '../../l10n/app_localizations.dart';
import '../player/cheats_manager.dart';
import '../player/widgets/per_game_settings_sheet.dart';
import 'library_screen.dart';
import 'widgets/game_detail_actions_bar.dart';
import 'widgets/game_detail_hero_banner.dart';
import 'widgets/game_detail_tabs.dart';

class GameDetailScreen extends StatefulWidget {
  static void Function(int delta)? get activeCycleTab =>
      GamepadNavigationController.onSecondaryCycleTab;
  static set activeCycleTab(void Function(int delta)? value) =>
      GamepadNavigationController.onSecondaryCycleTab = value;

  static VoidCallback? get activeStartPlay =>
      GamepadNavigationController.onSecondaryStartPlay;
  static set activeStartPlay(VoidCallback? value) =>
      GamepadNavigationController.onSecondaryStartPlay = value;

  final GameItem game;
  final bool coreReady;
  final void Function(int selectedDiscIndex, int? selectedSaveSlot) onPlay;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onPickCustomCover;
  final VoidCallback? onRemoveGame;

  const GameDetailScreen({
    super.key,
    required this.game,
    required this.coreReady,
    required this.onPlay,
    this.onToggleFavorite,
    this.onPickCustomCover,
    this.onRemoveGame,
  });

  @override
  State<GameDetailScreen> createState() => _GameDetailScreenState();
}

class _GameDetailScreenState extends State<GameDetailScreen> {
  int _tab = 0; // 0 = Visão geral, 1 = Saves, 2 = Conquistas, 3 = Informações
  int _selectedDiscIndex = 0;
  late bool _favorite;
  bool _loadingRa = false;
  bool _checkingCloudBeforePlay = false;
  bool _portingSave = false;
  Map<String, dynamic>? _raSummary;
  String? _raError;

  final FocusNode _playFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _favorite = widget.game.favorite;
    GameDetailScreen.activeCycleTab = (delta) {
      if (!mounted) return;
      setState(() => _tab = (_tab + delta + 4) % 4);
    };
    GameDetailScreen.activeStartPlay = () {
      if (!mounted || !widget.coreReady || _checkingCloudBeforePlay) return;
      unawaited(_handlePlayWithCloudCheck(null));
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playFocusNode.requestFocus();
    });
    if (PlayerProfileStore.instance.raConnected &&
        widget.game.romPath != null &&
        widget.game.system.isNotEmpty) {
      _loadAchievements();
    }
  }

  @override
  void dispose() {
    GameDetailScreen.activeCycleTab = null;
    GameDetailScreen.activeStartPlay = null;
    _playFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadAchievements() async {
    if (widget.game.romPath == null) return;
    setState(() {
      _loadingRa = true;
      _raError = null;
    });
    final res = await NativeBridge.instance.raPreviewGame(
      widget.game.system,
      widget.game.romPath!,
    );
    if (!mounted) return;
    setState(() {
      _loadingRa = false;
      _raSummary = res.summary;
      _raError = res.error;
    });
  }

  String get _gameId =>
      CheatsManager.safeGameSlug(widget.game.romPath ?? widget.game.title);

  String get _gameStem => CloudSyncHooksExtension.extractGameStem(
        widget.game.romPath,
        fallbackTitle: widget.game.title,
      );

  Future<void> _handlePlayWithCloudCheck(int? slot) async {
    if (_checkingCloudBeforePlay) return;
    if (widget.game.romPath != null &&
        CloudSyncService.instance.isConnected &&
        CloudSyncService.instance.autoSync) {
      setState(() => _checkingCloudBeforePlay = true);
      final preSync = await CloudSyncService.instance.syncBeforeGameLaunch(
        coreId: widget.game.coreId,
        gameStem: _gameStem,
        gameTitle: widget.game.title,
        timeout: const Duration(seconds: 3),
      );
      if (!mounted) return;
      setState(() => _checkingCloudBeforePlay = false);
      if (preSync.hasConflict) {
        await showDialog<void>(
          context: context,
          builder: (_) => CloudConflictDialog(
            service: CloudSyncService.instance,
            filterRelativePaths:
                preSync.gameConflicts.map((c) => c.relativePath).toSet(),
          ),
        );
        if (!mounted) return;
      }
    }
    if (!mounted) return;
    final selectedDisc = _selectedDiscIndex;
    final playCallback = widget.onPlay;
    Navigator.of(context).pop();
    playCallback(selectedDisc, slot);
  }

  Widget _buildSteamCloudStrip(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final svc = CloudSyncService.instance;

    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) {
        final status = svc.getGameCloudStatus(
          widget.game.coreId,
          _gameStem,
          gameTitle: widget.game.title,
        );
        final checking = _checkingCloudBeforePlay || status.isSyncing;

        final (IconData icon, Color color, String text, VoidCallback? onTap) =
            switch (status.state) {
          _ when checking => (
              Icons.sync_rounded,
              AppColors.accent,
              l10n?.cloudGameChecking ?? 'Verificando save na nuvem...',
              null,
            ),
          GameCloudState.conflict => (
              Icons.warning_amber_rounded,
              AppColors.warning,
              l10n?.cloudGameConflict ?? 'Conflito de save na nuvem',
              () => showDialog<void>(
                    context: context,
                    builder: (_) => CloudConflictDialog(
                      service: svc,
                      filterRelativePaths: status.conflicts
                          .map((c) => c.relativePath)
                          .toSet(),
                    ),
                  ),
            ),
          GameCloudState.pendingOffline => (
              Icons.cloud_upload_outlined,
              AppColors.warning,
              l10n?.cloudGamePendingOffline ?? 'Envio pendente (offline)',
              () => showCloudStatusSheet(context, service: svc),
            ),
          GameCloudState.synced => (
              Icons.cloud_done_rounded,
              AppColors.success,
              status.lastModifiedUtc != null
                  ? '${l10n?.cloudGameSynced ?? 'Save na nuvem atualizado'} · ${CloudSyncFormatters.formatRelativeTime(status.lastModifiedUtc, english: isEnglish, neverLabel: l10n?.cloudSheetNeverSynced, justNowLabel: l10n?.cloudSheetJustNow)}'
                  : (l10n?.cloudGameSynced ?? 'Save na nuvem atualizado'),
              () => showCloudStatusSheet(context, service: svc),
            ),
          GameCloudState.syncing => (
              Icons.sync_rounded,
              AppColors.accent,
              l10n?.cloudGameChecking ?? 'Verificando save na nuvem...',
              null,
            ),
          GameCloudState.disconnected => (
              Icons.cloud_off_rounded,
              AppColors.textMuted,
              l10n?.cloudGameDisconnected ?? 'Nuvem desconectada',
              () => showCloudStatusSheet(context, service: svc),
            ),
        };

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: InkWell(
                key: const ValueKey<String>('game-detail-cloud-status'),
                borderRadius: Radii.xsAll,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (checking)
                        SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: color,
                          ),
                        )
                      else
                        Icon(icon, size: 15, color: color),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(
                            fontSize: 12,
                            color: status.hasConflict || status.isPendingOffline
                                ? color
                                : AppColors.textMuted,
                            fontWeight: status.hasConflict
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (svc.isConnected && !checking)
              IconButton(
                key: const ValueKey<String>('game-detail-cloud-sync-btn'),
                visualDensity: VisualDensity.compact,
                iconSize: 15,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                tooltip: l10n?.cloudGameSyncNowTooltip ??
                    'Sincronizar save deste jogo agora',
                onPressed: () => unawaited(
                  svc.syncAfterGameSaveOrExit(
                    coreId: widget.game.coreId,
                    gameStem: _gameStem,
                    gameTitle: widget.game.title,
                    debounce: Duration.zero,
                    forceWhenManual: true,
                  ),
                ),
                icon: const Icon(
                  Icons.sync_rounded,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openPerGameSettings() async {
    await PerGameSettingsSheet.show(
      context,
      gameId: _gameId,
      gameTitle: widget.game.title,
    );
    if (mounted) setState(() {});
  }

  String _formatRomSize() {
    final path = widget.game.romPath;
    if (kIsWeb || path == null || path.isEmpty) return '—';
    try {
      final f = File(path);
      if (!f.existsSync()) return '—';
      final bytes = f.lengthSync();
      if (bytes >= 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
      }
      if (bytes >= 1024 * 1024) {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
      return '${(bytes / 1024).round()} KB';
    } catch (_) {
      return '—';
    }
  }

  String _statePath(int slot) {
    final safeName = widget.game.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${NativeBridge.instance.savesDir}${Platform.pathSeparator}${safeName}_slot$slot.state';
  }

  String _thumbPath(int slot) {
    final safeName = widget.game.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${NativeBridge.instance.savesDir}${Platform.pathSeparator}${safeName}_slot$slot.png';
  }

  List<DiscoveredGameSave> _discoverSaves() {
    if (kIsWeb) return const <DiscoveredGameSave>[];
    return GameSavePorter.listGameSaves(
      savesDir: NativeBridge.instance.savesDir,
      coreId: widget.game.coreId,
      gameStem: _gameStem,
      gameTitle: widget.game.title,
    );
  }

  Future<void> _importSave() async {
    if (_portingSave) return;
    final pickedPath = await NativeBridge.instance.pickSingleFile(
      title: 'Importar Save para ${widget.game.title}',
      windowsFilter:
          'Saves (*.srm;*.sav;*.mcr;*.eep;*.fla;*.dsv;*.state;*.state0;*.state1)|*.srm;*.sav;*.mcr;*.eep;*.fla;*.dsv;*.state;*.state0;*.state1|Todos os Arquivos (*.*)|*.*',
    );
    if (pickedPath == null || pickedPath.isEmpty || !mounted) return;

    setState(() => _portingSave = true);
    try {
      final res = await GameSavePorter.importSaveForGame(
        savesDir: NativeBridge.instance.savesDir,
        coreId: widget.game.coreId,
        gameStem: _gameStem,
        gameTitle: widget.game.title,
        sourcePath: pickedPath,
      );
      if (res.ok &&
          CloudSyncService.instance.isConnected &&
          CloudSyncService.instance.autoSync) {
        unawaited(
          CloudSyncService.instance.syncAfterGameSaveOrExit(
            coreId: widget.game.coreId,
            gameStem: _gameStem,
            gameTitle: widget.game.title,
            debounce: Duration.zero,
          ),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(res.message),
        ),
      );
    } finally {
      if (mounted) setState(() => _portingSave = false);
    }
  }

  Future<void> _exportSave(DiscoveredGameSave save) async {
    if (_portingSave) return;
    setState(() => _portingSave = true);
    try {
      final dest = await GameSavePorter.exportSave(save);
      if (!mounted) return;
      if (dest == null || dest.isEmpty) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Save exportado: $dest'),
        ),
      );
    } finally {
      if (mounted) setState(() => _portingSave = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(widget.game.coreId);
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();
    final hasOverride = PerGameSettingsStore.instance.hasOverride(_gameId);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            GameDetailHeroBanner(
              game: widget.game,
              brand: brand,
              hasCover: hasCover,
              onBack: () => Navigator.of(context).pop(),
            ),
            GameDetailActionsBar(
              game: widget.game,
              coreReady: widget.coreReady,
              favorite: _favorite,
              hasPerGameOverride: hasOverride,
              romSizeLabel: _formatRomSize(),
              playFocusNode: _playFocusNode,
              checkingCloud: _checkingCloudBeforePlay,
              cloudStatusStrip: _buildSteamCloudStrip(context),
              onPlay: () => unawaited(_handlePlayWithCloudCheck(null)),
              onToggleFavorite: () {
                setState(() => _favorite = !_favorite);
                widget.onToggleFavorite?.call();
              },
              onOpenPerGameSettings: _openPerGameSettings,
              onPickCustomCover: widget.onPickCustomCover,
              onRemoveGame: widget.onRemoveGame != null
                  ? () {
                      Navigator.of(context).pop();
                      widget.onRemoveGame!();
                    }
                  : null,
            ),
            GameDetailTabBar(
              selectedTab: _tab,
              onSelectTab: (index) => setState(() => _tab = index),
            ),
            const SizedBox(height: Spacing.xl),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xxl,
                0,
                Spacing.xxl,
                Spacing.xxl,
              ),
              child: AnimatedSwitcher(
                duration: Motion.medium,
                switchInCurve: Motion.standard,
                child: KeyedSubtree(
                  key: ValueKey<int>(_tab),
                  child: switch (_tab) {
                    0 => GameDetailOverviewTab(
                        game: widget.game,
                        brand: brand,
                        coreReady: widget.coreReady,
                        selectedDiscIndex: _selectedDiscIndex,
                        onSelectDisc: (i) =>
                            setState(() => _selectedDiscIndex = i),
                        hasPerGameOverride: hasOverride,
                        onOpenPerGameSettings: _openPerGameSettings,
                      ),
                    1 => GameDetailSavesTab(
                        statePathForSlot: _statePath,
                        thumbPathForSlot: _thumbPath,
                        onSelectSlot: (slot) =>
                            unawaited(_handlePlayWithCloudCheck(slot)),
                        gameSaves: _discoverSaves(),
                        onImportSave: _importSave,
                        onExportSave: _exportSave,
                        busy: _portingSave,
                      ),
                    2 => GameDetailAchievementsTab(
                        raConnected: PlayerProfileStore.instance.raConnected,
                        loading: _loadingRa,
                        error: _raError,
                        summary: _raSummary,
                      ),
                    _ => GameDetailInfoTab(game: widget.game),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
