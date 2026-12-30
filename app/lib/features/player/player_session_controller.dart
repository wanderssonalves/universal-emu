import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/cloud/cloud_sync_service.dart';
import '../../core/input/console_bindings.dart';
import '../../core/performance/adaptive_performance_manager.dart';
import '../../core/performance/core_performance_policy.dart';
import '../../core/performance/device_capabilities.dart';
import '../../core/performance/memory_thermal_managers.dart';
import '../../core/profile/player_profile.dart';
import '../../core/settings/per_game_settings.dart';
import '../../core/settings/performance_profile.dart';
import '../../core/theme/console_branding.dart';
import 'shader_pipeline.dart';
import 'video_texture_controller.dart';

part 'player_session_input.dart';
part 'player_session_saves.dart';

/// Retorna `true` apenas para cores que realmente exigem BIOS/firmware obrigatória.
bool coreRequiresMandatoryBios(String coreId) {
  final norm = coreId.trim().toLowerCase();
  return const <String>{
    'mednafen_saturn',
    'pcsx2',
    'lrps2',
    'ue_ps3',
    'rpcs3',
    'ue_vita',
    'vita3k',
    'ue_switch',
    'ryujinx',
    'ue_wiiu',
    'cemu',
  }.contains(norm);
}

/// Mensagem de fallback precisa quando o motor nativo não retorna detalhe textual.
String fallbackBootErrorMessage({
  required String coreId,
  required int code,
  required String biosDir,
}) {
  if (coreId == 'ue_wiiu' || coreId == 'cemu') {
    return 'Falha ao iniciar o Cemu. Verifique o jogo e o suporte a OpenGL 4.5.';
  }
  if (coreRequiresMandatoryBios(coreId)) {
    return 'Não foi possível iniciar o jogo (código $code).\nVerifique se o core está instalado e se a BIOS/firmware obrigatória está em:\n$biosDir';
  }
  if (coreId == 'citra' || coreId == 'azahar') {
    return 'Não foi possível iniciar o jogo de 3DS (código $code).\nVerifique se a ROM está descriptografada (.3ds/.cci) e se o dispositivo suporta OpenGL ES 3.0.';
  }
  return 'Não foi possível iniciar o jogo (código $code).\nVerifique se o arquivo da ROM está íntegro e no formato suportado pelo emulador.';
}

/// Bitmasks oficiais do libretro Joypad (`RETRO_DEVICE_ID_JOYPAD_*`).
class JoypadBits {
  static const int b = 1 << 0;
  static const int y = 1 << 1;
  static const int select = 1 << 2;
  static const int start = 1 << 3;
  static const int up = 1 << 4;
  static const int down = 1 << 5;
  static const int left = 1 << 6;
  static const int right = 1 << 7;
  static const int a = 1 << 8;
  static const int x = 1 << 9;
  static const int l = 1 << 10;
  static const int r = 1 << 11;
  static const int l2 = 1 << 12;
  static const int r2 = 1 << 13;
  static const int l3 = 1 << 14;
  static const int r3 = 1 << 15;
}

enum AspectMode { original, widescreen, pixelPerfect }

enum FilterMode { crisp, crtScanlines, lcdGrid }

/// Manages emulation session lifecycle, save/load states, auto-save, rewind,
/// RetroAchievements polling, volume/fast-forward, per-console input bindings,
/// and the native [VideoTextureController] / [ui.Image] frame pipeline.
class PlayerSessionController extends ChangeNotifier {
  final String gameTitle;
  final String system;
  final String coreId;
  final String? corePath;
  final String? romPath;
  final List<String> discs;
  final bool? initialCanSaveState;
  final Future<SaveStateResult> Function(String path, int expectedSessionId)?
      onSaveStateOverride;
  final Future<SaveStateResult> Function(String path, int expectedSessionId)?
      onLoadStateOverride;
  final VideoTextureController videoTexture;
  final String? savesDirOverride;
  final String? pathSeparatorOverride;
  final bool forceZeroCopyPullForTest;

  final DateTime _sessionStartedAt = DateTime.now();
  Timer? _raTimer;
  ui.Image? _currentFrame;
  int _frameWidth = 0;
  int _frameHeight = 0;
  int _lastFrameId = 0;
  bool _hasTextureFrame = false;
  bool _bottomLeftOrigin = false;
  bool _decodingFrame = false;
  bool _uploadingTexture = false;
  Map<String, dynamic>? _raBanner;
  bool _paused = false;
  double _volume = 1.0;
  double _speed = 1.0;
  int _activeDisc = 0;
  int _inputBitmask = 0;
  AspectMode _aspect = AspectMode.original;
  FilterMode _filter = FilterMode.crisp;
  bool _autoSaveLoad = true;
  bool _emulationStarted = false;
  bool _autoSavedOnExit = false;
  bool _canSaveState = false;
  int _sessionId = 0;
  final Set<int> _busySlots = <int>{};
  final Map<int, DateTime> _slotSavedAt = <int, DateTime>{};
  String? _toastMessage;
  String? _statusMessage;
  int _thumbVersion = 0;
  final Map<LogicalKeyboardKey, int> _customKeyMap =
      <LogicalKeyboardKey, int>{};
  bool _disposed = false;
  int _prevPadState = 0;
  bool _comboHeld = false;
  int _controllerPollCounter = 0;
  bool _physicalControllerConnected = false;

  // Real live telemetry (measured from actual rendered frameIds + Rust counters)
  int _fpsWindowStartUs = 0;
  int _fpsWindowFrames = 0;
  int _lastNewFrameUs = 0;
  double _measuredFps = 0.0;
  double _measuredFrametimeMs = 0.0;
  int _droppedFrames = 0;
  int _audioUnderruns = 0;
  int _currentInternalScale = 1;
  AdaptivePerformanceManager? _adaptiveManager;
  Timer? _adaptiveTimer;
  PerformanceProfileId _activeProfile = PerformanceProfileId.automatico;

  PlayerSessionController({
    required this.gameTitle,
    required this.system,
    required this.coreId,
    this.corePath,
    this.romPath,
    this.discs = const <String>['Disco 1'],
    this.initialCanSaveState,
    this.onSaveStateOverride,
    this.onLoadStateOverride,
    VideoTextureController? videoTextureController,
    this.savesDirOverride,
    this.pathSeparatorOverride,
    this.forceZeroCopyPullForTest = false,
  }) : videoTexture = videoTextureController ?? VideoTextureController() {
    if (initialCanSaveState != null) {
      _canSaveState = initialCanSaveState!;
    }
    _physicalControllerConnected =
        NativeBridge.instance.listInputDevices().isNotEmpty;
  }

  ConsoleBrand get brand => ConsoleBranding.of(coreId);
  String get gameStem => CloudSyncHooksExtension.extractGameStem(
        romPath,
        fallbackTitle: gameTitle,
      );
  ui.Image? get currentFrame => _currentFrame;
  int get frameWidth => _frameWidth;
  int get frameHeight => _frameHeight;
  bool get hasTextureFrame => _hasTextureFrame;
  bool get bottomLeftOrigin => _bottomLeftOrigin;
  Map<String, dynamic>? get raBanner => _raBanner;
  bool get paused => _paused;
  double get volume => _volume;
  double get speed => _speed;
  int get activeDisc => _activeDisc;
  AspectMode get aspect => _aspect;
  FilterMode get filter => _filter;
  bool get autoSaveLoad => _autoSaveLoad;
  bool get emulationStarted => _emulationStarted;
  bool get canSaveState => _canSaveState;
  int get sessionId => _sessionId;
  Set<int> get busySlots => _busySlots;
  Map<int, DateTime> get slotSavedAt => _slotSavedAt;
  String? get toastMessage => _toastMessage;
  String? get statusMessage => _statusMessage;
  int get thumbVersion => _thumbVersion;
  bool get physicalControllerConnected => _physicalControllerConnected;
  double get measuredFps => _measuredFps;
  double get measuredFrametimeMs => _measuredFrametimeMs;
  double get frametimeP95Ms => _adaptiveManager?.frametimeP95Ms ?? 0.0;
  double get emulationSpeedPercent =>
      _adaptiveManager?.averageSpeedPercent ??
      (_measuredFps > 0 ? (_measuredFps / 60.0 * 100.0).clamp(0.0, 200.0) : 100.0);
  int get droppedFrames => _droppedFrames;
  int get audioUnderruns => _audioUnderruns;
  String get activeProfileLabel =>
      PerformanceProfiles.specFor(_activeProfile).label;
  String get adaptiveTierLabel =>
      HardwareDetector.instance.currentTier.label;
  String? get lastAdaptiveAction =>
      _adaptiveManager?.lastAdjustment?.description;
  bool get supportsInternalScale =>
      CorePerformancePolicies.of(coreId).supportsInternalScale;
  int get currentInternalScale =>
      _adaptiveManager?.currentScale ?? _currentInternalScale;

  void setInternalScale(int scale) {
    final clamped = scale.clamp(1, 4);
    _currentInternalScale = clamped;
    unawaited(_persistCoreResolution(clamped));
    if (_emulationStarted && CorePerformancePolicies.of(coreId).supportsHwAccel) {
      showToast('Resolução ${clamped}x salva — reinicie o jogo para aplicar');
    } else {
      NativeBridge.instance.setCoreResolution(coreId, clamped);
      showToast('Resolução interna ${clamped}x');
    }
    _safeNotify();
  }

  Future<void> _persistCoreResolution(int scale) async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
      final res = map['coreResolutions'] is Map
          ? Map<String, dynamic>.from(map['coreResolutions'] as Map)
          : <String, dynamic>{};
      res[coreId] = scale;
      map['coreResolutions'] = res;
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }
  String get backendLabel {
    if (_canUseNativeZeroCopyPull) {
      return (!kIsWeb && Platform.isAndroid)
          ? 'ANativeWindow Zero-Copy'
          : 'DXGI/PixelBuffer Zero-Copy';
    }
    if (useNativeTexture) return 'SurfaceTexture';
    return 'Software Image';
  }
  @visibleForTesting
  bool get isRaTimerActive => _raTimer?.isActive ?? false;

  @visibleForTesting
  void syncRaTimerWithProfile({bool? raConnectedOverride}) {
    _raTimer?.cancel();
    final connected =
        raConnectedOverride ?? PlayerProfileStore.instance.raConnected;
    if (connected && !_disposed) {
      _raTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        _pollRetroAchievements();
      });
    } else {
      _raTimer = null;
    }
  }

  bool get useNativeTexture =>
      videoTexture.isAvailable &&
      _filter == FilterMode.crisp &&
      shaderPreset == VideoShaderPreset.none;

  bool get _canUseNativeZeroCopyPull =>
      ((!kIsWeb && (Platform.isWindows || Platform.isAndroid)) ||
          forceZeroCopyPullForTest) &&
      useNativeTexture &&
      videoTexture.isPullFromBridgeAvailable;

  VideoShaderPreset get shaderPreset => switch (_filter) {
        FilterMode.crtScanlines => VideoShaderPreset.crt,
        FilterMode.lcdGrid => VideoShaderPreset.lcdGrid,
        FilterMode.crisp => VideoShaderPreset.none,
      };

  /// Returns `true` only for genuine 2D pixel-art consoles.
  /// 3D consoles (3DS, DS, PSP, PS1, N64, Dreamcast, GC/Wii, PS2) must NEVER
  /// fall back to blocky nearest-neighbor scaling (`FilterQuality.none`) when
  /// rendering at native 1x resolutions like 400x480 or 256x384.
  bool get isLowResPixelArt =>
      !CorePerformancePolicies.of(coreId).is3d &&
      ((_frameWidth > 0 && _frameWidth < 480) ||
          (_frameHeight > 0 && _frameHeight < 360));

  double get aspectValue {
    switch (_aspect) {
      case AspectMode.original:
        if (_frameWidth > 0 && _frameHeight > 0) {
          return _frameWidth / _frameHeight;
        }
        return const {'ue_wiiu', 'ue_ps3', 'ue_vita', 'ue_switch'}
                .contains(coreId)
            ? 16 / 9
            : 4 / 3;
      case AspectMode.widescreen:
        return 16 / 9;
      case AspectMode.pixelPerfect:
        return 1.25;
    }
  }

  set bottomLeftOrigin(bool value) {
    if (_bottomLeftOrigin != value) {
      _bottomLeftOrigin = value;
      _safeNotify();
    }
  }

  bool get isTouchScreenConsole {
    final c = coreId.toLowerCase();
    final s = system.toLowerCase();
    return c.contains('melonds') ||
        c.contains('desmume') ||
        c.contains('citra') ||
        c.contains('azahar') ||
        s.contains('nds') ||
        s.contains('3ds') ||
        s.contains('nintendo ds');
  }

  int elapsedSeconds() =>
      DateTime.now().difference(_sessionStartedAt).inSeconds;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Loads persisted preferences/bindings, registers the optional native
  /// texture, and boots the emulation core.
  Future<void> initialize() async {
    unawaited(videoTexture.createTexture());
    unawaited(_loadCustomBindings());
    await _bootEmulation();
  }

  void onFrameTick() {
    if (_paused || _decodingFrame || _uploadingTexture || _disposed) return;
    if (_canUseNativeZeroCopyPull) {
      unawaited(_pullBridgeFrame());
      return;
    }
    _pollAndDispatchFrame();
  }

  void _recordRenderedFrame(int newFrameId, {bool countDropped = true}) {
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    if (countDropped && _lastFrameId > 0 && newFrameId > _lastFrameId + 1) {
      _droppedFrames += newFrameId - _lastFrameId - 1;
    }
    if (_lastNewFrameUs > 0) {
      final dtMs = (nowUs - _lastNewFrameUs) / 1000.0;
      _measuredFrametimeMs = _measuredFrametimeMs == 0.0
          ? dtMs
          : (_measuredFrametimeMs * 0.8 + dtMs * 0.2);
    }
    _lastNewFrameUs = nowUs;
    if (_fpsWindowStartUs == 0) {
      _fpsWindowStartUs = nowUs;
    }
    _fpsWindowFrames++;
    final elapsedUs = nowUs - _fpsWindowStartUs;
    if (elapsedUs >= 1000000) {
      _measuredFps = (_fpsWindowFrames * 1000000.0) / elapsedUs;
      _fpsWindowStartUs = nowUs;
      _fpsWindowFrames = 0;
      _safeNotify();
    }
  }

  void _pollAndDispatchFrame() {
    final frame = NativeBridge.instance.pollFrame();
    if (frame == null) return;
    _recordRenderedFrame(frame.frameId);
    _lastFrameId = frame.frameId;

    if (useNativeTexture) {
      unawaited(_pushTextureFrame(frame.rgba, frame.width, frame.height));
    } else {
      updateFramebuffer(frame.rgba, frame.width, frame.height);
    }
  }

  Future<void> _pullBridgeFrame() async {
    if (_uploadingTexture || _disposed) return;
    _uploadingTexture = true;
    var fallbackToPoll = false;
    try {
      final meta = await videoTexture.pullFromBridge(_lastFrameId);
      if (_disposed) return;
      if (meta != null) {
        final changed = _frameWidth != meta.width ||
            _frameHeight != meta.height ||
            _bottomLeftOrigin != meta.bottomLeft ||
            !_hasTextureFrame;
        _recordRenderedFrame(meta.frameId);
        _lastFrameId = meta.frameId;
        _frameWidth = meta.width;
        _frameHeight = meta.height;
        _bottomLeftOrigin = meta.bottomLeft;
        _hasTextureFrame = true;
        if (changed) {
          _safeNotify();
        }
      } else if (!videoTexture.isPullFromBridgeAvailable) {
        fallbackToPoll = true;
      }
    } finally {
      _uploadingTexture = false;
    }
    if (fallbackToPoll && !_disposed) {
      _pollAndDispatchFrame();
    }
  }

  Future<void> _pushTextureFrame(
    Uint8List rgbaBytes,
    int width,
    int height,
  ) async {
    if (_uploadingTexture || _disposed) return;
    _uploadingTexture = true;
    try {
      final accepted = await videoTexture.pushFrame(rgbaBytes, width, height);
      if (_disposed) return;
      if (accepted) {
        final dimsChanged =
            _frameWidth != width || _frameHeight != height || !_hasTextureFrame;
        _frameWidth = width;
        _frameHeight = height;
        _hasTextureFrame = true;
        if (dimsChanged) {
          _safeNotify();
        }
      } else {
        updateFramebuffer(rgbaBytes, width, height);
      }
    } finally {
      _uploadingTexture = false;
    }
  }

  void updateFramebuffer(Uint8List rgbaBytes, int width, int height) {
    if (_decodingFrame || _disposed) return;
    _decodingFrame = true;
    try {
      ui.decodeImageFromPixels(
        rgbaBytes,
        width,
        height,
        ui.PixelFormat.rgba8888,
        (ui.Image img) {
          _decodingFrame = false;
          if (_disposed) {
            img.dispose();
            return;
          }
          final prev = _currentFrame;
          _currentFrame = img;
          _frameWidth = width;
          _frameHeight = height;
          _safeNotify();
          if (prev != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => prev.dispose());
          }
        },
      );
    } catch (_) {
      _decodingFrame = false;
    }
  }

  Future<void> _bootEmulation() async {
    final cPath = corePath;
    final rPath = romPath;
    if (cPath == null || rPath == null) {
      _statusMessage =
          'Modo Preview (adicione um arquivo de ROM real para jogar)';
      _safeNotify();
      return;
    }

    _statusMessage = 'Iniciando ${brand.deviceCode}...';
    _safeNotify();
    await _applyActivePerformanceProfile();
    if (system.isNotEmpty) {
      NativeBridge.instance.setNextSystem(system);
    }
    final (code: code, message: message) =
        await NativeBridge.instance.startEmulation(
      corePath: cPath,
      romPath: rPath,
    );

    if (_disposed) return;
    if (code != 0) {
      _statusMessage = message ??
          fallbackBootErrorMessage(
            coreId: coreId,
            code: code,
            biosDir: NativeBridge.instance.biosDir,
          );
      _safeNotify();
      return;
    }

    _emulationStarted = true;
    final sid = NativeBridge.instance.currentSessionId();
    _sessionId = sid;
    _canSaveState = initialCanSaveState ?? NativeBridge.instance.canSaveState();
    _startAdaptiveTelemetryLoop();
    _safeNotify();

    syncRaTimerWithProfile();

    Future<void>.delayed(const Duration(milliseconds: 350), () async {
      if (_disposed ||
          !_autoSaveLoad ||
          !_canSaveState ||
          romPath == null ||
          _sessionId != sid) {
        return;
      }
      if (!kIsWeb && File(statePath(0)).existsSync()) {
        final res = await NativeBridge.instance.loadStateConfirmed(
          statePath(0),
          expectedSessionId: sid,
        );
        if (!_isStaleSessionResponse(res, sid) && res.isOk) {
          showToast('Quick Resume carregado');
        }
      }
    });
  }

  Future<void> _applyActivePerformanceProfile() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? jsonDecode(raw) as Map<String, dynamic>
          : const <String, dynamic>{};
      final slug = (romPath ?? gameTitle).trim();
      final gameId = slug.isEmpty
          ? 'game'
          : slug
              .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
              .toLowerCase();
      final perGame = PerGameSettingsStore.instance.getOverride(gameId);
      final profile = PerformanceProfiles.fromWire(
        perGame?.performanceProfile ?? (map['performanceProfile'] as String?),
      );
      _activeProfile = profile;
      final savedRes = map['coreResolutions'];
      int? explicitScale;
      if (perGame?.performanceProfile == null &&
          savedRes is Map &&
          savedRes[coreId] is num) {
        explicitScale = (savedRes[coreId] as num).toInt();
      }
      final caps = await HardwareDetector.instance.detect();
      final policy = CorePerformancePolicies.of(coreId);
      final tier = caps.classifyTier();

      // Free invisible Flutter image caches before heavy 3D cores on low-RAM phones.
      if (caps.isAndroid && (policy.is3d || tier.isLowEnd)) {
        MemoryPressureManager.instance.releaseNonEssentialCaches(
          aggressive: tier == PerformanceTier.muitoBaixo,
        );
      }

      final resolved = PerformanceProfiles.resolveForCore(
        profile: profile,
        coreId: coreId,
        capabilities: caps,
        explicitScaleOverride: explicitScale,
      );
      _currentInternalScale = resolved.scale;
      PerformanceProfiles.applyToBridge(
        profile: profile,
        coreId: coreId,
        isAndroid: !kIsWeb && Platform.isAndroid,
        capabilities: caps,
        explicitScaleOverride: explicitScale,
      );
      final spec = PerformanceProfiles.specFor(profile);
      _adaptiveManager = AdaptivePerformanceManager(
        policy: policy,
        tier: tier,
        initialScale: resolved.scale,
        maxAllowedScale: policy.recommendedAndroidScale(tier).clamp(1, 2),
        initialFrameskipMode: resolved.frameskipMode,
        initialAudioBufferMs: resolved.audioBufferMs,
        initialOptionalShaderActive: _filter != FilterMode.crisp,
        enabled: spec.enableRealTimeAdaptation,
        callbacks: AdaptiveActionCallbacks(
          onDisableOptionalShader: () {
            if (_filter != FilterMode.crisp) {
              _filter = FilterMode.crisp;
              _safeNotify();
            }
          },
          // Never hot-resize GLES FBO mid-session on HW-accelerated cores (causes black
          // screens / viewport corruption on Citra/Dolphin/GLES drivers); persist for next boot.
          onSetInternalScale: (s) {
            _currentInternalScale = s;
            if (!policy.supportsHwAccel) {
              NativeBridge.instance.setCoreResolution(coreId, s);
            } else {
              unawaited(_persistCoreResolution(s));
            }
          },
          onSetFrameskipMode: (m) {
            NativeBridge.instance.setAutoFrameskip(m);
          },
          onSetAudioBufferMs: (ms) {
            NativeBridge.instance.setAudioBufferMs(ms);
          },
        ),
      );
    } catch (_) {}
  }

  void _startAdaptiveTelemetryLoop() {
    _adaptiveTimer?.cancel();
    _adaptiveTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _paused || !_emulationStarted) return;
      final counters = NativeBridge.instance.getPerfCounters();
      final underruns = counters?.audioUnderruns ?? 0;
      final skips = counters?.readbackSkips ?? 0;
      final lastFrameUs = counters?.frameTimeUs ?? 0;
      final targetFps =
          (counters != null && counters.targetFps > 0) ? counters.targetFps : 60.0;
      _audioUnderruns = underruns;
      final mgr = _adaptiveManager;
      if (mgr == null) return;
      final ftMs = _measuredFrametimeMs > 0
          ? _measuredFrametimeMs
          : (lastFrameUs / 1000.0);
      if (ftMs <= 0 && _measuredFps <= 0) return;
      final caps = HardwareDetector.instance.current;
      final adj = mgr.recordSample(
        PerformanceSample(
          fps: _measuredFps > 0 ? _measuredFps : targetFps,
          targetFps: targetFps,
          frametimeMs: ftMs,
          droppedFrames: _droppedFrames + skips,
          audioUnderruns: underruns,
          thermalStatus: caps.thermalStatus,
          thermalHeadroom: caps.thermalHeadroom,
          powerSaveMode: caps.isPowerSaveMode,
        ),
      );
      if (adj != null) {
        _safeNotify();
      }
    });
  }

  void showToast(String msg) {
    _toastMessage = msg;
    _safeNotify();
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (!_disposed && _toastMessage == msg) {
        _toastMessage = null;
        _safeNotify();
      }
    });
  }

  Future<void> _pollRetroAchievements() async {
    if (_disposed) return;
    final events = NativeBridge.instance.raPollEvents();
    if (events.isEmpty) return;
    for (final ev in events) {
      final kind = (ev['kind'] as String?) ?? '';
      if (kind == 'achievement_triggered') {
        final achId = (ev['achievementId'] as int?) ?? 0;
        final title = (ev['title'] as String?) ?? 'Conquista';
        final desc = (ev['description'] as String?) ?? '';
        final points = (ev['points'] as int?) ?? 0;
        final hardcore = (ev['hardcore'] as bool?) ?? false;
        final xp = await PlayerProfileStore.instance.awardRetroAchievement(
          achievementId: achId,
          title: title,
          description: desc,
          gameTitle: gameTitle,
          points: points,
          hardcore: hardcore,
        );
        if (_disposed) return;
        _showRaBanner({
          'title': title,
          'description': desc,
          'points': points,
          'hardcore': hardcore,
          'xp': xp,
        });
      } else if (kind == 'game_completed') {
        showToast('Jogo Masterizado no RetroAchievements!');
      } else if (kind == 'disconnected' || kind == 'reconnected') {
        final msg = (ev['message'] as String?) ?? '';
        if (msg.isNotEmpty) showToast(msg);
      }
    }
  }

  void _showRaBanner(Map<String, dynamic> banner) {
    _raBanner = banner;
    _safeNotify();
    Future<void>.delayed(const Duration(milliseconds: 4500), () {
      if (!_disposed && identical(_raBanner, banner)) {
        _raBanner = null;
        _safeNotify();
      }
    });
  }

  Map<String, dynamic>? raGameSummary() =>
      NativeBridge.instance.raGameSummary();

  void togglePause() {
    _paused = !_paused;
    if (_paused) {
      NativeBridge.instance.pause();
      showToast('Jogo pausado');
    } else {
      NativeBridge.instance.resume();
      _safeNotify();
    }
  }

  void resetConsole() {
    NativeBridge.instance.reset();
    showToast('Console reiniciado');
  }

  void triggerShakeOrTouch() {
    NativeBridge.instance.triggerShakeOrTouch(shake: true, touch: true);
    showToast('Agitar Controle (Shake) / Toque enviado');
  }

  void setAspect(AspectMode mode) {
    _aspect = mode;
    _safeNotify();
    unawaited(savePlayerPreferences());
  }

  void setFilter(FilterMode mode) {
    _filter = mode;
    if (shaderPreset != VideoShaderPreset.none) {
      unawaited(ShaderPipeline.load(shaderPreset));
    }
    _safeNotify();
    unawaited(savePlayerPreferences());
  }

  void setVolume(double v) {
    _volume = v;
    NativeBridge.instance.setVolume(v);
    _safeNotify();
  }

  void setSpeed(double v) {
    _speed = v;
    NativeBridge.instance.setFastForward(v);
    showToast('Velocidade ${v.toInt()}x');
  }

  void toggleFastForward() {
    setSpeed(_speed > 1.0 ? 1.0 : 2.0);
  }

  void selectDisc(int index) {
    _activeDisc = index;
    NativeBridge.instance.swapDisc(index);
    showToast('${discs[index]} inserido');
  }

  /// Manually persists current state (when supported) and triggers an immediate
  /// Google Drive upload for this game from the in-game Quick Menu.
  Future<void> syncCurrentSaveToCloud({
    String sentToast = 'Save enviado para o Google Drive ✓',
    String queuedToast = 'Sem internet: save salvo na fila offline da nuvem',
  }) async {
    if (_emulationStarted && _canSaveState && romPath != null) {
      await NativeBridge.instance.saveStateConfirmed(
        statePath(0),
        expectedSessionId: _sessionId,
      );
    }
    final res = await CloudSyncService.instance.syncAfterGameSaveOrExit(
      coreId: coreId,
      gameStem: gameStem,
      gameTitle: gameTitle,
      debounce: Duration.zero,
      forceWhenManual: true,
    );
    if (_disposed) return;
    if (res.hasErrors || res.queued > 0) {
      showToast(queuedToast);
    } else {
      showToast(sentToast);
    }
  }

  @override
  void dispose() {
    final shouldSyncOnExit = _emulationStarted && romPath != null;
    final exitCoreId = coreId;
    final exitStem = gameStem;
    final exitTitle = gameTitle;
    _disposed = true;
    _raTimer?.cancel();
    _adaptiveTimer?.cancel();
    autoSaveQuickResume();
    NativeBridge.instance.stop();
    if (shouldSyncOnExit) {
      unawaited(
        NativeBridge.instance.waitPendingSessionOps().then((_) {
          return CloudSyncService.instance.syncAfterGameSaveOrExit(
            coreId: exitCoreId,
            gameStem: exitStem,
            gameTitle: exitTitle,
          );
        }),
      );
    }
    _currentFrame?.dispose();
    _currentFrame = null;
    unawaited(videoTexture.dispose());
    super.dispose();
  }
}
