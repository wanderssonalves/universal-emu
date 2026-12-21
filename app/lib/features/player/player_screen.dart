import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/profile/player_profile.dart';
import '../../core/settings/per_game_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import 'cheats_manager.dart';
import 'mobile_touch_controls.dart';
import 'player_session_controller.dart';
import 'shader_pipeline.dart';
import 'widgets/cheats_sheet.dart';
import 'widgets/core_options_sheet.dart';
import 'widgets/per_game_settings_sheet.dart';
import 'widgets/player_hud_overlay.dart';
import 'widgets/player_quick_menu.dart';

export 'player_session_controller.dart'
    show AspectMode, FilterMode, JoypadBits, PlayerSessionController;

/// Tela de emulação com Padrão de Aparência Unificado + loop real de vídeo sincronizado ao VSync via `Ticker`.
class PlayerScreen extends StatefulWidget {
  /// Verdadeiro enquanto uma sessão de emulação (PlayerScreen) estiver ativa.
  static bool isActive = false;

  final String gameTitle;
  final String system;
  final String coreId;
  final String? corePath;
  final String? romPath;
  final List<String> discs;
  final bool? initialCanSaveState;
  final bool initialShowMenu;
  final Future<SaveStateResult> Function(String path, int expectedSessionId)?
      onSaveStateOverride;
  final Future<SaveStateResult> Function(String path, int expectedSessionId)?
      onLoadStateOverride;

  const PlayerScreen({
    super.key,
    required this.gameTitle,
    this.system = '',
    this.coreId = 'mgba',
    this.corePath,
    this.romPath,
    this.discs = const <String>['Disco 1'],
    this.initialCanSaveState,
    this.initialShowMenu = false,
    this.onSaveStateOverride,
    this.onLoadStateOverride,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const MethodChannel _windowChannel =
      MethodChannel('universal_emu/window');

  late final PlayerSessionController _session;
  final FocusNode _focusNode = FocusNode();
  final FocusScopeNode _menuFocusScope = FocusScopeNode();
  Ticker? _frameTicker;
  Timer? _padShortcutTimer;
  bool _showMenu = false;
  bool _enteredFullscreenOnBoot = false;
  bool _editingTouchLayout = false;
  bool _showMobileQuickBar = false;
  bool? _touchControlsOverride; // null = auto, true = force show, false = force hide
  bool _touchHapticsEnabled = true;
  bool _autoHideTouchWithGamepad = true;
  Offset? _touchPointerPos;
  DateTime _lastTouchDispatch = DateTime.fromMillisecondsSinceEpoch(0);
  double _shaderTime = 0.0;

  ConsoleBrand get _brand => _session.brand;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PlayerScreen.isActive = true;
    _showMenu = widget.initialShowMenu;
    _session = PlayerSessionController(
      gameTitle: widget.gameTitle,
      system: widget.system,
      coreId: widget.coreId,
      corePath: widget.corePath,
      romPath: widget.romPath,
      discs: widget.discs,
      initialCanSaveState: widget.initialCanSaveState,
      onSaveStateOverride: widget.onSaveStateOverride,
      onLoadStateOverride: widget.onLoadStateOverride,
    );
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);
    _padShortcutTimer = Timer.periodic(
      const Duration(milliseconds: 30),
      (_) => _pollPlayerGamepad(),
    );
    _enterFullscreen();
    unawaited(_loadTouchPreferences());
    _bootSession();
  }

  Future<void> _loadTouchPreferences() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      if (raw == null || raw.isEmpty || !mounted) return;
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return;
      final haptics = (map['touchHapticsEnabled'] as bool?) ?? true;
      final autoHide = (map['autoHideTouchWithGamepad'] as bool?) ??
          (map['hideTouchWithGamepad'] as bool?) ??
          true;
      if (mounted &&
          (haptics != _touchHapticsEnabled ||
              autoHide != _autoHideTouchWithGamepad)) {
        setState(() {
          _touchHapticsEnabled = haptics;
          _autoHideTouchWithGamepad = autoHide;
        });
      }
    } catch (_) {}
  }

  bool get _rewindBlockedByHardcore =>
      PlayerProfileStore.instance.raConnected &&
      PlayerProfileStore.instance.raHardcore;

  void _triggerRewind() {
    if (_rewindBlockedByHardcore) {
      _session.showToast(
        'Rewind bloqueado no modo RetroAchievements Hardcore',
      );
      return;
    }
    final rewound = NativeBridge.instance.rewindStep();
    _session.showToast(rewound ? 'Rewind' : 'Rewind indisponível');
  }

  String get _gameId =>
      CheatsManager.safeGameSlug(widget.romPath ?? widget.gameTitle);

  void _applyPerGameOverride(PerGameOverride? override) {
    if (override == null) return;
    switch (override.aspectMode) {
      case 'original':
        _session.setAspect(AspectMode.original);
      case 'widescreen':
        _session.setAspect(AspectMode.widescreen);
      case 'pixelPerfect':
        _session.setAspect(AspectMode.pixelPerfect);
    }
    switch (override.shaderPreset) {
      case 'crisp':
        _session.setFilter(FilterMode.crisp);
      case 'crtScanlines':
        _session.setFilter(FilterMode.crtScanlines);
      case 'lcdGrid':
        _session.setFilter(FilterMode.lcdGrid);
    }
    if (override.rewindEnabled != null) {
      NativeBridge.instance.setRewindEnabled(override.rewindEnabled!);
    }
  }

  Future<void> _bootSession() async {
    await _session.initialize();
    if (!PerGameSettingsStore.instance.isLoaded) {
      await PerGameSettingsStore.instance.load();
    }
    if (mounted) {
      _applyPerGameOverride(
        PerGameSettingsStore.instance.getOverride(_gameId),
      );
    }
    if (!mounted || !_session.emulationStarted) return;
    _frameTicker?.dispose();
    _frameTicker = createTicker(_onFrameTick)..start();
  }

  void _onFrameTick(Duration elapsed) {
    if (!mounted) return;
    _shaderTime = elapsed.inMicroseconds / 1000000.0;
    _session.onFrameTick();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _session.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      }
    }
  }

  Future<void> _enterFullscreen() async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      return;
    }
    try {
      final alreadyFullscreen =
          await _windowChannel.invokeMethod<bool>('isFullscreen') ?? false;
      if (!alreadyFullscreen) {
        await _windowChannel.invokeMethod<bool>('setFullscreen', true);
        _enteredFullscreenOnBoot = true;
      }
    } catch (_) {
      // Ignore on platforms without the native desktop window channel.
    }
  }

  void _openAchievementsModal() {
    showDialog<void>(
      context: context,
      builder: (_) => PlayerAchievementsDialog(
        summary: _session.raGameSummary(),
        raConnected: PlayerProfileStore.instance.raConnected,
      ),
    );
  }

  void _openCoreOptionsModal() {
    CoreOptionsSheet.show(
      context,
      coreName: widget.coreId,
    );
  }

  void _openCheatsModal() {
    CheatsSheet.show(
      context,
      gameSlug: _gameId,
      gameTitle: widget.gameTitle,
    );
  }

  void _openPerGameSettingsModal() {
    PerGameSettingsSheet.show(
      context,
      gameId: _gameId,
      gameTitle: widget.gameTitle,
      onChanged: _applyPerGameOverride,
    );
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        event is KeyDownEvent) {
      setState(() => _showMenu = !_showMenu);
      return true;
    }
    return _session.handleGameplayKey(event, showMenu: _showMenu);
  }

  void _pollPlayerGamepad() {
    if (!mounted) return;
    _session.pollGamepadShortcuts(
      showMenu: _showMenu,
      menuFocusScope: _menuFocusScope,
      onCloseMenu: () => setState(() => _showMenu = false),
      onToggleMenu: () {
        setState(() => _showMenu = !_showMenu);
        if (_showMenu) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _menuFocusScope.requestFocus();
              _menuFocusScope.nextFocus();
            }
          });
        }
      },
    );
  }

  void _dispatchCanvasTouch(Offset localPos, {bool immediate = false}) {
    final now = DateTime.now();
    if (!immediate && now.difference(_lastTouchDispatch).inMilliseconds < 16) {
      return;
    }
    _lastTouchDispatch = now;
    NativeBridge.instance.triggerShakeOrTouch(shake: false, touch: true);
    setState(() => _touchPointerPos = localPos);
  }

  void _clearCanvasTouch() {
    if (_touchPointerPos != null) setState(() => _touchPointerPos = null);
  }

  void _exitPlayer() {
    _session.autoSaveQuickResume();
    Navigator.of(context).pop(_session.elapsedSeconds());
  }

  void _togglePause() {
    _session.togglePause();
    if (!_session.paused && _showMenu) {
      setState(() => _showMenu = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PlayerScreen.isActive = false;
    HardwareKeyboard.instance.removeHandler(_onHardwareKeyEvent);
    _padShortcutTimer?.cancel();
    _frameTicker?.stop();
    _frameTicker?.dispose();
    _frameTicker = null;
    _session.dispose();
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    if (_enteredFullscreenOnBoot) {
      _windowChannel
          .invokeMethod<bool>('setFullscreen', false)
          .catchError((_) => false);
    }
    _focusNode.dispose();
    _menuFocusScope.dispose();
    super.dispose();
  }

  Widget _buildNativeTexture(int textureId, FilterQuality filterQuality) {
    Widget texture = Texture(
      textureId: textureId,
      filterQuality: filterQuality,
    );
    if (_session.bottomLeftOrigin) {
      texture = Transform.scale(scaleY: -1.0, child: texture);
    }
    return texture;
  }

  Widget _buildVideoSurface(bool isWidescreenFill) {
    final filterQuality =
        (_session.aspect == AspectMode.pixelPerfect || _session.isLowResPixelArt)
            ? FilterQuality.none
            : FilterQuality.high;
    final textureId = _session.videoTexture.textureId;
    final hasLiveTexture = _session.hasTextureFrame && textureId != null;

    if (_session.useNativeTexture && hasLiveTexture) {
      return _buildNativeTexture(textureId, filterQuality);
    }

    final frame = _session.currentFrame;
    if (frame != null || hasLiveTexture) {
      // Keeps displaying the live native Texture until the first decoded
      // ui.Image arrives when switching from crisp to a GLSL shader.
      return VideoShaderView(
        image: frame,
        preset: _session.shaderPreset,
        fit: isWidescreenFill ? BoxFit.fill : BoxFit.contain,
        filterQuality: filterQuality,
        time: _shaderTime,
        fallback: hasLiveTexture
            ? _buildNativeTexture(textureId, filterQuality)
            : null,
      );
    }

    return PlayerViewportPlaceholder(
      brand: _brand,
      gameTitle: widget.gameTitle,
      emulationStarted: _session.emulationStarted,
      statusMessage: _session.statusMessage,
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final platform = Theme.of(context).platform;
    final isMobile = platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        screenSize.shortestSide < 650;

    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        final brand = _brand;
        final isWidescreenFill = _session.aspect == AspectMode.widescreen;
        final useFallbackOverlay = _session.filter != FilterMode.crisp &&
            ShaderPipeline.getCached(_session.shaderPreset) == null;

        final gameViewport = Container(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildVideoSurface(isWidescreenFill),
              if (useFallbackOverlay &&
                  _session.filter == FilterMode.crtScanlines)
                const IgnorePointer(
                  child: CustomPaint(painter: PlayerScanlinePainter()),
                ),
              if (useFallbackOverlay && _session.filter == FilterMode.lcdGrid)
                const IgnorePointer(
                  child: CustomPaint(painter: PlayerLcdGridPainter()),
                ),
              if (_session.isTouchScreenConsole && _touchPointerPos != null)
                Positioned(
                  left: _touchPointerPos!.dx - 14,
                  top: _touchPointerPos!.dy - 14,
                  child: IgnorePointer(
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: brand.primary.withValues(alpha: 0.9),
                          width: 2,
                        ),
                        color: brand.primary.withValues(alpha: 0.25),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );

        final autoShowVirtual =
            !_autoHideTouchWithGamepad || !_session.physicalControllerConnected;
        final showVirtualControls = isMobile &&
            (_editingTouchLayout ||
                (_touchControlsOverride ?? autoShowVirtual));

        final canvasWidget = _session.isTouchScreenConsole
            ? GestureDetector(
                onTapDown: (d) =>
                    _dispatchCanvasTouch(d.localPosition, immediate: true),
                onTapUp: (_) => _clearCanvasTouch(),
                onTapCancel: _clearCanvasTouch,
                onPanStart: (d) =>
                    _dispatchCanvasTouch(d.localPosition, immediate: true),
                onPanUpdate: (d) => _dispatchCanvasTouch(d.localPosition),
                onPanEnd: (_) => _clearCanvasTouch(),
                onPanCancel: _clearCanvasTouch,
                child: gameViewport,
              )
            : GestureDetector(
                onTap: () => setState(() => _showMenu = !_showMenu),
                child: gameViewport,
              );

        return Focus(
          focusNode: _focusNode,
          autofocus: true,
          child: Scaffold(
            backgroundColor: AppColors.bg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                Container(color: AppColors.bg),
                isWidescreenFill
                    ? SizedBox.expand(child: canvasWidget)
                    : Center(
                        child: AspectRatio(
                          aspectRatio: _session.aspectValue,
                          child: canvasWidget,
                        ),
                      ),
                if (showVirtualControls && !_showMenu)
                  MobileTouchControls(
                    brand: brand,
                    coreId: widget.coreId,
                    system: widget.system,
                    isEditing: _editingTouchLayout,
                    hapticsEnabled: _touchHapticsEnabled,
                    speed: _session.speed,
                    onToggleFastForward: _session.toggleFastForward,
                    onRewind: _triggerRewind,
                    rewindBlockedByHardcore: _rewindBlockedByHardcore,
                    onExitEditor: () {
                      setState(() => _editingTouchLayout = false);
                      _session.showToast('Layout touch salvo');
                    },
                    onButton: _session.setButton,
                  ),
                if (isMobile && !_showMenu && !_editingTouchLayout)
                  PlayerMobileQuickBar(
                    brand: brand,
                    expanded: _showMobileQuickBar,
                    canSaveState: _session.canSaveState,
                    speed: _session.speed,
                    onExpand: () => setState(() => _showMobileQuickBar = true),
                    onCollapse: () =>
                        setState(() => _showMobileQuickBar = false),
                    onQuickSave: () {
                      setState(() => _showMobileQuickBar = false);
                      _session.saveStateSlot(1);
                    },
                    onQuickLoad: () {
                      setState(() => _showMobileQuickBar = false);
                      _session.loadStateSlot(1);
                    },
                    onToggleSpeed: _session.toggleFastForward,
                    onEditLayout: () {
                      setState(() {
                        _showMobileQuickBar = false;
                        _touchControlsOverride = true;
                        _editingTouchLayout = true;
                      });
                    },
                    onOpenMenu: () {
                      setState(() {
                        _showMobileQuickBar = false;
                        _showMenu = true;
                      });
                    },
                    onExit: _exitPlayer,
                  ),
                if (_session.speed > 1.0)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: SafeArea(
                      child: IgnorePointer(
                        child: Container(
                          key: const ValueKey('player-speed-badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.scrim.withValues(alpha: 0.68),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: brand.primary.withValues(alpha: 0.7),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.fast_forward_rounded,
                                size: 13,
                                color: brand.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _session.speed == _session.speed.roundToDouble()
                                    ? '${_session.speed.toInt()}x'
                                    : '${_session.speed.toStringAsFixed(1)}x',
                                style: AppTypography.mono.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_session.raBanner != null)
                  PlayerAchievementBanner(banner: _session.raBanner!),
                if (_session.toastMessage != null)
                  PlayerToastBanner(
                    brand: brand,
                    message: _session.toastMessage!,
                  ),
                if (_showMenu)
                  PlayerQuickMenu(
                    brand: brand,
                    gameTitle: widget.gameTitle,
                    isMobile: isMobile,
                    menuFocusScope: _menuFocusScope,
                    paused: _session.paused,
                    canSaveState: _session.canSaveState,
                    busySlots: _session.busySlots,
                    slotSavedAt: _session.slotSavedAt,
                    thumbVersion: _session.thumbVersion,
                    thumbPathForSlot: _session.thumbPath,
                    showVirtualControls: showVirtualControls,
                    aspect: _session.aspect,
                    filter: _session.filter,
                    volume: _session.volume,
                    speed: _session.speed,
                    discs: widget.discs,
                    activeDisc: _session.activeDisc,
                    onClose: () => setState(() => _showMenu = false),
                    onTogglePause: _togglePause,
                    onReset: _session.resetConsole,
                    onShakeOrTouch: _session.triggerShakeOrTouch,
                    onOpenAchievements: _openAchievementsModal,
                    onOpenCoreOptions: _openCoreOptionsModal,
                    onOpenCheats: _openCheatsModal,
                    onOpenPerGameSettings: _openPerGameSettingsModal,
                    onEditTouchLayout: () {
                      if (_touchHapticsEnabled) {
                        HapticFeedback.selectionClick();
                      }
                      setState(() {
                        _showMenu = false;
                        _touchControlsOverride = true;
                        _editingTouchLayout = true;
                      });
                    },
                    onToggleVirtualControls: () {
                      if (_touchHapticsEnabled) {
                        HapticFeedback.selectionClick();
                      }
                      setState(() {
                        final currentlyVisible =
                            _touchControlsOverride ?? autoShowVirtual;
                        _touchControlsOverride = !currentlyVisible;
                      });
                    },
                    onSaveSlot: _session.saveStateSlot,
                    onLoadSlot: _session.loadStateSlot,
                    onAspectChanged: _session.setAspect,
                    onFilterChanged: _session.setFilter,
                    onVolumeChanged: _session.setVolume,
                    onVolumeChangeEnd: _session.savePlayerPreferences,
                    onSpeedChanged: _session.setSpeed,
                    onSelectDisc: _session.selectDisc,
                    onExitPlayer: _exitPlayer,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
