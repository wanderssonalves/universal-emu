import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/cloud/cloud_sync_service.dart';
import '../../core/controllers/gamepad_navigation_controller.dart';
import '../../core/profile/player_profile.dart';
import '../../core/settings/per_game_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../l10n/app_localizations.dart';
import 'cheats_manager.dart';
import 'mobile_touch_controls.dart';
import 'player_session_controller.dart';
import 'shader_pipeline.dart';
import 'widgets/cheats_sheet.dart';
import 'widgets/core_options_sheet.dart';
import 'widgets/dual_screen_viewport.dart';
import 'widgets/per_game_settings_sheet.dart';
import 'widgets/performance_hud.dart';
import 'widgets/player_hud_overlay.dart';
import 'widgets/player_quick_menu.dart';

export 'player_session_controller.dart'
    show AspectMode, FilterMode, JoypadBits, PlayerSessionController;

part 'player_screen_modals.dart';

/// Tela de emulação com Padrão de Aparência Unificado + loop real de vídeo sincronizado ao VSync via `Ticker`.
class PlayerScreen extends StatefulWidget {
  /// Verdadeiro enquanto uma sessão de emulação (PlayerScreen) estiver ativa.
  static bool get isActive => GamepadNavigationController.isPlayerActive;
  static set isActive(bool value) =>
      GamepadNavigationController.isPlayerActive = value;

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
  static const MethodChannel _androidChannel =
      MethodChannel('universal_emu/android');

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
  bool _showPerformanceHud = false;
  Offset? _touchPointerPos;
  DateTime _lastTouchDispatch = DateTime.fromMillisecondsSinceEpoch(0);
  double _shaderTime = 0.0;
  DualScreenProfile? _dualScreenProfile;
  DualScreenLayoutMode _dualPortraitLayout = DualScreenLayoutMode.topBottom;
  DualScreenLayoutMode _dualLandscapeLayout =
      DualScreenLayoutMode.hybridLandscape;
  DualScreenLayoutMode? _dualPerGameLayoutOverride;
  bool _dualSwapped = false;
  double _dualPrimaryRatio = 0.68;
  bool _dualPrimaryOnRight = false;
  DualScreenCustomRects _dualCustomRects = const DualScreenCustomRects();
  bool _dualLidClosed = false;
  bool _dualMicActive = false;
  bool _editingDualCustomLayout = false;

  ConsoleBrand get _brand => _session.brand;

  DualScreenLayoutMode _activeDualLayout(Size screenSize) {
    if (_dualPerGameLayoutOverride != null) return _dualPerGameLayoutOverride!;
    final isPortrait = screenSize.height > screenSize.width;
    return isPortrait ? _dualPortraitLayout : _dualLandscapeLayout;
  }

  String _dualLayoutLabel(DualScreenLayoutMode mode) => switch (mode) {
        DualScreenLayoutMode.hybridLandscape => 'Híbrido (Grande + Pequena)',
        DualScreenLayoutMode.topBottom => 'Vertical (Cima / Baixo)',
        DualScreenLayoutMode.sideBySide => 'Lado a Lado',
        DualScreenLayoutMode.singleScreen => 'Tela Única',
        DualScreenLayoutMode.custom => 'Personalizado',
      };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PlayerScreen.isActive = true;
    _showMenu = widget.initialShowMenu;
    _dualScreenProfile = DualScreenProfile.resolve(
      coreId: widget.coreId,
      system: widget.system,
    );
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
      final showPerfHud = (map['showPerformanceHud'] as bool?) ?? false;
      final autoHide = (map['autoHideTouchWithGamepad'] as bool?) ??
          (map['hideTouchWithGamepad'] as bool?) ??
          true;
      final portraitLayout = DualScreenLayoutModeCodec.fromWireName(
            map['dualScreenPortraitLayout'] as String?,
          ) ??
          DualScreenLayoutMode.topBottom;
      final landscapeLayout = DualScreenLayoutModeCodec.fromWireName(
            map['dualScreenLandscapeLayout'] as String?,
          ) ??
          DualScreenLayoutMode.hybridLandscape;
      final swapped = (map['dualScreenSwapped'] as bool?) ?? false;
      final ratio = ((map['dualScreenPrimaryRatio'] as num?)?.toDouble() ??
              0.68)
          .clamp(0.55, 0.80);
      final onRight = (map['dualScreenPrimaryOnRight'] as bool?) ?? false;
      final rawCustom = map['dualScreenCustomRects'];
      final customRects = rawCustom is Map<String, dynamic>
          ? DualScreenCustomRects.fromJson(rawCustom)
          : const DualScreenCustomRects();
      if (mounted) {
        setState(() {
          _touchHapticsEnabled = haptics;
          _showPerformanceHud = showPerfHud;
          _autoHideTouchWithGamepad = autoHide;
          _dualPortraitLayout = portraitLayout;
          _dualLandscapeLayout = landscapeLayout;
          _dualSwapped = swapped;
          _dualPrimaryRatio = ratio;
          _dualPrimaryOnRight = onRight;
          _dualCustomRects = customRects;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveBoolSetting(String key, bool value) async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
      map[key] = value;
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }

  Future<void> _saveDualScreenPreferences() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
      map['dualScreenPortraitLayout'] = _dualPortraitLayout.wireName;
      map['dualScreenLandscapeLayout'] = _dualLandscapeLayout.wireName;
      map['dualScreenSwapped'] = _dualSwapped;
      map['dualScreenPrimaryRatio'] = _dualPrimaryRatio;
      map['dualScreenPrimaryOnRight'] = _dualPrimaryOnRight;
      map['dualScreenCustomRects'] = _dualCustomRects.toJson();
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }

  void _swapDualScreens() {
    setState(() => _dualSwapped = !_dualSwapped);
    _session.showToast(
      _dualSwapped ? 'Telas invertidas (Touch principal)' : 'Telas padrão',
    );
    unawaited(_saveDualScreenPreferences());
  }

  void _setDualLayoutForOrientation(
    DualScreenLayoutMode mode,
    Size screenSize,
  ) {
    final isPortrait = screenSize.height > screenSize.width;
    setState(() {
      _dualPerGameLayoutOverride = null;
      if (isPortrait) {
        _dualPortraitLayout = mode;
      } else {
        _dualLandscapeLayout = mode;
      }
    });
    _session.showToast('Layout: ${_dualLayoutLabel(mode)}');
    unawaited(_saveDualScreenPreferences());
  }

  void _cycleDualLayout(Size screenSize) {
    final current = _activeDualLayout(screenSize);
    _setDualLayoutForOrientation(current.nextQuickMode, screenSize);
  }

  void _toggleDualPrimarySide() {
    setState(() => _dualPrimaryOnRight = !_dualPrimaryOnRight);
    _session.showToast(
      _dualPrimaryOnRight
          ? 'Tela principal à direita'
          : 'Tela principal à esquerda',
    );
    unawaited(_saveDualScreenPreferences());
  }

  void _setDualPrimaryRatio(double ratio) {
    setState(() => _dualPrimaryRatio = ratio.clamp(0.55, 0.80));
    unawaited(_saveDualScreenPreferences());
  }

  void _toggleDualLid() {
    final next = !_dualLidClosed;
    setState(() => _dualLidClosed = next);
    _session.setLidClosed(next);
    _session.showToast(next ? 'Tampa fechada' : 'Tampa aberta');
  }

  void _setDualMicBlow(bool active) {
    if (_dualMicActive != active) {
      setState(() => _dualMicActive = active);
    }
    _session.setMicBlow(active);
  }

  Future<void> _saveDualScreenForGame(Size screenSize) async {
    final current =
        PerGameSettingsStore.instance.getOverride(_gameId) ??
            const PerGameOverride();
    final layout = _activeDualLayout(screenSize);
    await PerGameSettingsStore.instance.setOverride(
      _gameId,
      current.copyWith(
        dualScreenLayout: layout.wireName,
        dualScreenSwapped: _dualSwapped,
        dualScreenPrimaryRatio: _dualPrimaryRatio,
      ),
    );
    _session.showToast('Layout Dual-Screen salvo para este jogo');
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
    final dsLayout =
        DualScreenLayoutModeCodec.fromWireName(override.dualScreenLayout);
    if (dsLayout != null ||
        override.dualScreenSwapped != null ||
        override.dualScreenPrimaryRatio != null) {
      setState(() {
        if (dsLayout != null) _dualPerGameLayoutOverride = dsLayout;
        if (override.dualScreenSwapped != null) {
          _dualSwapped = override.dualScreenSwapped!;
        }
        if (override.dualScreenPrimaryRatio != null) {
          _dualPrimaryRatio = override.dualScreenPrimaryRatio!.clamp(0.55, 0.80);
        }
      });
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

  void _setAndroidKeepScreenOn(bool enabled) {
    if (kIsWeb || !Platform.isAndroid) return;
    _androidChannel
        .invokeMethod<bool>(
          'setKeepScreenOn',
          <String, dynamic>{'enabled': enabled},
        )
        .catchError((_) => false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _session.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        _setAndroidKeepScreenOn(true);
      }
    }
  }

  Future<void> _enterFullscreen() async {
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      _setAndroidKeepScreenOn(true);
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

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        event is KeyDownEvent) {
      setState(() => _showMenu = !_showMenu);
      return true;
    }
    if (_dualScreenProfile != null &&
        !_showMenu &&
        event.logicalKey == LogicalKeyboardKey.tab &&
        event is KeyDownEvent) {
      _swapDualScreens();
      return true;
    }
    return _session.handleGameplayKey(event, showMenu: _showMenu);
  }

  void _pollPlayerGamepad() {
    if (!mounted) return;
    _session.pollGamepadShortcuts(
      showMenu: _showMenu,
      menuFocusScope: _menuFocusScope,
      onSwapDualScreen: _dualScreenProfile != null ? _swapDualScreens : null,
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
      _setAndroidKeepScreenOn(false);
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

        final dualProfile = _dualScreenProfile;
        final activeDualLayout = dualProfile != null
            ? _activeDualLayout(screenSize)
            : DualScreenLayoutMode.hybridLandscape;
        final filterQuality = _session.aspect == AspectMode.pixelPerfect
            ? FilterQuality.none
            : (_session.isLowResPixelArt
                ? FilterQuality.medium
                : FilterQuality.high);
        final textureId = _session.videoTexture.textureId;
        final hasLiveTexture = _session.hasTextureFrame && textureId != null;

        final Widget primaryViewport = dualProfile != null
            ? SizedBox.expand(
                child: DualScreenViewport(
                  profile: dualProfile,
                  mode: activeDualLayout,
                  swapScreens: _dualSwapped,
                  primaryRatio: _dualPrimaryRatio,
                  primaryOnRight: _dualPrimaryOnRight,
                  customRects: _dualCustomRects,
                  isEditingCustomLayout: _editingDualCustomLayout,
                  onCustomRectsChanged: (next) {
                    setState(() => _dualCustomRects = next);
                  },
                  brand: brand,
                  textureId: hasLiveTexture ? textureId : null,
                  frameWidth: _session.frameWidth,
                  frameHeight: _session.frameHeight,
                  useNativeTexture: _session.useNativeTexture && hasLiveTexture,
                  bottomLeftOrigin: _session.bottomLeftOrigin,
                  image: _session.currentFrame,
                  shaderPreset: _session.shaderPreset,
                  filterQuality: filterQuality,
                  shaderTime: _shaderTime,
                  placeholder: PlayerViewportPlaceholder(
                    brand: brand,
                    gameTitle: widget.gameTitle,
                    emulationStarted: _session.emulationStarted,
                    statusMessage: _session.statusMessage,
                  ),
                  onPointerChanged: _session.setPointer,
                  onTopScreenTap: isMobile
                      ? null
                      : () => setState(() => _showMenu = !_showMenu),
                ),
              )
            : (isWidescreenFill
                ? SizedBox.expand(child: canvasWidget)
                : Center(
                    child: AspectRatio(
                      aspectRatio: _session.aspectValue,
                      child: canvasWidget,
                    ),
                  ));

        final Widget framedViewport =
            (showVirtualControls &&
                    screenSize.height > screenSize.width &&
                    !isWidescreenFill)
                ? SafeArea(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: 6,
                        bottom: screenSize.height * 0.42,
                      ),
                      child: primaryViewport,
                    ),
                  )
                : primaryViewport;

        return Focus(
          focusNode: _focusNode,
          autofocus: true,
          child: Scaffold(
            backgroundColor: AppColors.bg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                Container(color: AppColors.bg),
                RepaintBoundary(
                  key: const ValueKey('player-video-repaint-boundary'),
                  child: framedViewport,
                ),
                if (_editingDualCustomLayout)
                  Positioned(
                    bottom: 18,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      child: Center(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: brand.primary,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: () {
                            setState(() => _editingDualCustomLayout = false);
                            unawaited(_saveDualScreenPreferences());
                            _session.showToast('Posição das telas salva');
                          },
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Concluir Edição das Telas'),
                        ),
                      ),
                    ),
                  ),
                if (showVirtualControls && !_showMenu)
                  RepaintBoundary(
                    key: const ValueKey('player-touch-repaint-boundary'),
                    child: MobileTouchControls(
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
                  ),
                RepaintBoundary(
                  key: const ValueKey('player-hud-repaint-boundary'),
                  child: PlayerHudOverlay(
                    brand: brand,
                    isMobile: isMobile,
                    showDualQuickBar: false,
                    dualSwapped: _dualSwapped,
                    dualPrimaryOnRight: _dualPrimaryOnRight,
                    dualLidClosed: _dualLidClosed,
                    dualMicActive: _dualMicActive,
                    onSwapDualScreens: _swapDualScreens,
                    onCycleDualLayout: () => _cycleDualLayout(screenSize),
                    onToggleDualPrimarySide: _toggleDualPrimarySide,
                    onDualMicBlowChanged: _setDualMicBlow,
                    onToggleDualLid: _toggleDualLid,
                    showMobileQuickBar:
                        isMobile && !_showMenu && !_editingTouchLayout,
                    mobileQuickBarExpanded: _showMobileQuickBar,
                    canSaveState: _session.canSaveState,
                    speed: _session.speed,
                    onExpandMobileQuickBar: () =>
                        setState(() => _showMobileQuickBar = true),
                    onCollapseMobileQuickBar: () =>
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
                    raBanner: _session.raBanner,
                    toastMessage: _session.toastMessage,
                    showPerformanceHud: _showPerformanceHud,
                    coreId: widget.coreId,
                    backendLabel: _session.backendLabel,
                    frameWidth: _session.frameWidth,
                    frameHeight: _session.frameHeight,
                    fps: _session.measuredFps,
                    frametimeMs: _session.measuredFrametimeMs,
                    droppedFrames: _session.droppedFrames,
                    perfTelemetry: PlayerPerfTelemetry(
                      frametimeP95Ms: _session.frametimeP95Ms,
                      emulationSpeedPercent: _session.emulationSpeedPercent,
                      audioUnderruns: _session.audioUnderruns,
                      profileLabel: _session.activeProfileLabel,
                      tierLabel: _session.adaptiveTierLabel,
                      lastAdaptiveAction: _session.lastAdaptiveAction,
                    ),
                    onPerfSnapshotCopied: () =>
                        _session.showToast('Telemetria copiada (JSON)'),
                  ),
                ),
                if (_showMenu)
                  ListenableBuilder(
                    listenable: CloudSyncService.instance,
                    builder: (context, _) {
                      final l10n = AppLocalizations.of(context);
                      return PlayerQuickMenu(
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
                        showCloudSyncAction:
                            CloudSyncService.instance.isConnected,
                        isCloudSyncing: CloudSyncService.instance.isSyncing,
                        onSyncCloudSave: () => unawaited(
                          _session.syncCurrentSaveToCloud(
                            sentToast: l10n?.playerCloudSaveSentToast ??
                                'Save enviado para o Google Drive ✓',
                            queuedToast: l10n?.playerCloudSaveQueuedToast ??
                                'Sem internet: save salvo na fila offline da nuvem',
                          ),
                        ),
                        showPerformanceHud: _showPerformanceHud,
                        onTogglePerformanceHud: () {
                          final next = !_showPerformanceHud;
                          setState(() => _showPerformanceHud = next);
                          unawaited(_saveBoolSetting('showPerformanceHud', next));
                        },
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
                        isDualScreen: dualProfile != null,
                        dualScreenLayout: activeDualLayout,
                        dualScreenSwapped: _dualSwapped,
                        dualScreenPrimaryRatio: _dualPrimaryRatio,
                        dualScreenPrimaryOnRight: _dualPrimaryOnRight,
                        dualLidClosed: _dualLidClosed,
                        dualMicActive: _dualMicActive,
                        onToggleDualLid: _toggleDualLid,
                        onDualMicBlowChanged: _setDualMicBlow,
                        supportsInternalScale: _session.supportsInternalScale,
                        currentInternalScale: _session.currentInternalScale,
                        onInternalScaleChanged: _session.setInternalScale,
                        onDualScreenLayoutChanged: (mode) =>
                            _setDualLayoutForOrientation(mode, screenSize),
                        onDualScreenSwap: _swapDualScreens,
                        onDualScreenRatioChanged: _setDualPrimaryRatio,
                        onDualScreenToggleSide: _toggleDualPrimarySide,
                        onDualScreenEditCustom: () {
                          setState(() {
                            _showMenu = false;
                            _editingDualCustomLayout = true;
                          });
                        },
                        onDualScreenSavePerGame: () =>
                            unawaited(_saveDualScreenForGame(screenSize)),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
