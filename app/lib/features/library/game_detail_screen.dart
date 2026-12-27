import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/controllers/gamepad_navigation_controller.dart';
import '../../core/profile/player_profile.dart';
import '../../core/settings/per_game_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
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
      if (!mounted || !widget.coreReady) return;
      widget.onPlay(_selectedDiscIndex, null);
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
    return '${NativeBridge.instance.savesDir}\\${safeName}_slot$slot.state';
  }

  String _thumbPath(int slot) {
    final safeName = widget.game.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${NativeBridge.instance.savesDir}\\${safeName}_slot$slot.png';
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
              onPlay: () {
                Navigator.of(context).pop();
                widget.onPlay(_selectedDiscIndex, null);
              },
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
                        onSelectSlot: (slot) {
                          Navigator.of(context).pop();
                          widget.onPlay(_selectedDiscIndex, slot);
                        },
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
