import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/input/console_bindings.dart';
import '../../core/profile/player_profile.dart';
import '../../core/theme/console_branding.dart';
import 'shader_pipeline.dart';
import 'video_texture_controller.dart';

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

  bool get isLowResPixelArt =>
      (_frameWidth > 0 && _frameWidth < 480) ||
      (_frameHeight > 0 && _frameHeight < 360);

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

  String _joinSavePath(String fileName) {
    final sep = pathSeparatorOverride ?? Platform.pathSeparator;
    final rawDir = savesDirOverride ?? NativeBridge.instance.savesDir;
    final cleanDir = rawDir.replaceAll(RegExp(r'[/\\]+$'), '');
    if (cleanDir.isEmpty) {
      return fileName;
    }
    return '$cleanDir$sep$fileName';
  }

  String statePath(int slot) {
    final safeName = gameTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return _joinSavePath('${safeName}_slot$slot.state');
  }

  String thumbPath(int slot) {
    final safeName = gameTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return _joinSavePath('${safeName}_slot$slot.png');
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

  void onAppPaused() {
    if (_emulationStarted &&
        _canSaveState &&
        _autoSaveLoad &&
        romPath != null) {
      NativeBridge.instance.saveState(statePath(0));
    }
  }

  Future<void> _loadCustomBindings() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      if (raw == null || raw.isEmpty || _disposed) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;

      final autoSaveLoad = map['autoSaveLoad'] as bool?;
      final globalAspect = map['globalAspect'] as String?;
      final globalFilter = map['globalFilter'] as String?;
      final playerVolume = (map['playerVolume'] as num?)?.toDouble();
      final rewindEnabled = map['rewindEnabled'] as bool?;
      if (rewindEnabled != null) {
        NativeBridge.instance.setRewindEnabled(rewindEnabled);
      }

      final globalBindings =
          ConsoleBindingsResolver.parseGlobalBindings(map['bindings']);
      final consoleBindings =
          ConsoleBindingsResolver.parseConsoleBindings(map['consoleBindings']);
      final resolved = ConsoleBindingsResolver.resolve(
        coreId: coreId,
        globalBindings: globalBindings,
        consoleBindings: consoleBindings,
        defaults: const <String, String>{},
      );

      final parsed = <LogicalKeyboardKey, int>{};
      for (final entry in resolved.entries) {
        final bit = _buttonNameToBit(entry.key);
        if (bit == null) continue;
        final key = _parseBindingKey(entry.value);
        if (key != null) {
          parsed[key] = bit;
        }
      }

      if (_disposed) return;
      if (autoSaveLoad != null) _autoSaveLoad = autoSaveLoad;
      if (globalAspect != null) {
        _aspect = switch (globalAspect) {
          'widescreen' => AspectMode.widescreen,
          'pixelPerfect' => AspectMode.pixelPerfect,
          _ => AspectMode.original,
        };
      }
      if (globalFilter != null) {
        _filter = switch (globalFilter) {
          'crtScanlines' => FilterMode.crtScanlines,
          'lcdGrid' => FilterMode.lcdGrid,
          _ => FilterMode.crisp,
        };
        if (shaderPreset != VideoShaderPreset.none) {
          unawaited(ShaderPipeline.load(shaderPreset));
        }
      }
      if (playerVolume != null) {
        _volume = playerVolume.clamp(0.0, 1.0);
        NativeBridge.instance.setVolume(_volume);
      }
      if (parsed.isNotEmpty) {
        _customKeyMap
          ..clear()
          ..addAll(parsed);
      }
      _safeNotify();
    } catch (_) {}
  }

  Future<void> savePlayerPreferences() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? (jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};
      map['globalAspect'] = switch (_aspect) {
        AspectMode.widescreen => 'widescreen',
        AspectMode.pixelPerfect => 'pixelPerfect',
        AspectMode.original => 'original',
      };
      map['globalFilter'] = switch (_filter) {
        FilterMode.crtScanlines => 'crtScanlines',
        FilterMode.lcdGrid => 'lcdGrid',
        FilterMode.crisp => 'crisp',
      };
      map['playerVolume'] = _volume;
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }

  int? _buttonNameToBit(String name) {
    switch (name.trim().toUpperCase()) {
      case 'A':
        return JoypadBits.a;
      case 'B':
        return JoypadBits.b;
      case 'X':
        return JoypadBits.x;
      case 'Y':
        return JoypadBits.y;
      case 'LT':
      case 'LB':
        return JoypadBits.l;
      case 'RT':
      case 'RB':
      case 'R':
        return JoypadBits.r;
      case 'UP':
        return JoypadBits.up;
      case 'DOWN':
        return JoypadBits.down;
      case 'LEFT':
        return JoypadBits.left;
      case 'RIGHT':
        return JoypadBits.right;
      case 'START':
        return JoypadBits.start;
      case 'SELECT':
        return JoypadBits.select;
      default:
        return null;
    }
  }

  LogicalKeyboardKey? _parseBindingKey(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parenMatch = RegExp(r'\(([^()]+)\)').allMatches(trimmed).lastOrNull;
    final token = (parenMatch?.group(1) ?? trimmed).trim().toUpperCase();
    if (token.length == 1) {
      final code = token.codeUnitAt(0);
      if (code >= 65 && code <= 90) {
        return LogicalKeyboardKey(token.toLowerCase().codeUnitAt(0));
      }
      if (code >= 48 && code <= 57) {
        return LogicalKeyboardKey(code);
      }
    }
    switch (token) {
      case 'ENTER':
      case 'RETURN':
        return LogicalKeyboardKey.enter;
      case 'SPACE':
      case 'ESPAÇO':
        return LogicalKeyboardKey.space;
      case 'SHIFT':
      case 'RSHIFT':
        return LogicalKeyboardKey.shiftRight;
      case 'LSHIFT':
        return LogicalKeyboardKey.shiftLeft;
      case 'TAB':
        return LogicalKeyboardKey.tab;
      case 'BACKSPACE':
        return LogicalKeyboardKey.backspace;
      case 'UP':
      case 'ARROWUP':
        return LogicalKeyboardKey.arrowUp;
      case 'DOWN':
      case 'ARROWDOWN':
        return LogicalKeyboardKey.arrowDown;
      case 'LEFT':
      case 'ARROWLEFT':
        return LogicalKeyboardKey.arrowLeft;
      case 'RIGHT':
      case 'ARROWRIGHT':
        return LogicalKeyboardKey.arrowRight;
      default:
        return null;
    }
  }

  String _saveStatusMessage(SaveStateResult result, {required bool isSave}) {
    final action = isSave ? 'salvar' : 'carregar';
    return switch (result.status) {
      SaveStateStatus.unsupported =>
        'Save states não são suportados por este motor. O save interno do jogo continua separado.',
      SaveStateStatus.diskError => 'Erro de disco ao $action save state.',
      SaveStateStatus.incompatibleState =>
        'Save state incompatível ou corrompido.',
      SaveStateStatus.sessionClosed => 'Sessão encerrada; operação ignorada.',
      SaveStateStatus.timeout => 'Tempo esgotado ao $action save state.',
      SaveStateStatus.coreFailed || SaveStateStatus.pending =>
        result.message.isNotEmpty
            ? 'Falha ao $action save state: ${result.message}'
            : 'Falha ao $action save state.',
      SaveStateStatus.ok => isSave ? 'Estado salvo' : 'Estado carregado',
    };
  }

  bool _isStaleSessionResponse(SaveStateResult result, int expectedSessionId) {
    if (_disposed) return true;
    if (expectedSessionId != 0 && _sessionId != expectedSessionId) return true;
    if (result.sessionId != 0 &&
        expectedSessionId != 0 &&
        result.sessionId != expectedSessionId) {
      return true;
    }
    return false;
  }

  Future<void> saveStateSlot(int slot) async {
    if (!_canSaveState) {
      showToast(
        'Save states indisponíveis neste motor. O save interno do jogo continua separado.',
      );
      return;
    }
    if (_busySlots.contains(slot)) return;

    final expectedSessionId = _sessionId;
    _busySlots.add(slot);
    _safeNotify();
    final path = statePath(slot);
    final result = onSaveStateOverride != null
        ? await onSaveStateOverride!(path, expectedSessionId)
        : await NativeBridge.instance.saveStateConfirmed(
            path,
            expectedSessionId: expectedSessionId,
          );

    if (_isStaleSessionResponse(result, expectedSessionId)) return;
    _busySlots.remove(slot);

    if (!result.isOk) {
      if (result.status == SaveStateStatus.unsupported) {
        _canSaveState = false;
      }
      _safeNotify();
      showToast(_saveStatusMessage(result, isSave: true));
      return;
    }

    _slotSavedAt[slot] = DateTime.now();
    _safeNotify();

    if (!kIsWeb && _currentFrame != null) {
      try {
        final byteData =
            await _currentFrame!.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final file = File(thumbPath(slot));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
          await FileImage(file).evict();
          if (!_disposed && _sessionId == expectedSessionId) {
            _thumbVersion++;
            _safeNotify();
          }
        }
      } catch (_) {
        // Thumbnail capture failed, but the save state itself succeeded.
      }
    }
    if (!_disposed && _sessionId == expectedSessionId) {
      showToast('Save state salvo no Slot $slot');
    }
  }

  Future<void> loadStateSlot(int slot) async {
    if (!_canSaveState) {
      showToast(
        'Save states indisponíveis neste motor. O save interno do jogo continua separado.',
      );
      return;
    }
    if (_busySlots.contains(slot)) return;

    final expectedSessionId = _sessionId;
    _busySlots.add(slot);
    _safeNotify();
    final path = statePath(slot);
    final result = onLoadStateOverride != null
        ? await onLoadStateOverride!(path, expectedSessionId)
        : await NativeBridge.instance.loadStateConfirmed(
            path,
            expectedSessionId: expectedSessionId,
          );

    if (_isStaleSessionResponse(result, expectedSessionId)) return;
    _busySlots.remove(slot);

    if (!result.isOk) {
      if (result.status == SaveStateStatus.unsupported) {
        _canSaveState = false;
      }
      _safeNotify();
      showToast(_saveStatusMessage(result, isSave: false));
      return;
    }

    _safeNotify();
    showToast('Slot $slot carregado');
  }

  void onFrameTick() {
    if (_paused || _decodingFrame || _uploadingTexture || _disposed) return;
    if (_canUseNativeZeroCopyPull) {
      unawaited(_pullBridgeFrame());
      return;
    }
    _pollAndDispatchFrame();
  }

  void _pollAndDispatchFrame() {
    final frame = NativeBridge.instance.pollFrame();
    if (frame == null) return;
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
    _safeNotify();

    _raTimer?.cancel();
    _raTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _pollRetroAchievements();
    });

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

  void autoSaveQuickResume() {
    if (_autoSaveLoad &&
        _canSaveState &&
        _emulationStarted &&
        !_autoSavedOnExit &&
        romPath != null) {
      _autoSavedOnExit = true;
      NativeBridge.instance.saveState(statePath(0));
    }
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

  Map<String, dynamic>? raGameSummary() =>
      NativeBridge.instance.raGameSummary();

  void setButton(int bit, bool pressed) {
    final next = pressed ? (_inputBitmask | bit) : (_inputBitmask & ~bit);
    if (next != _inputBitmask) {
      _inputBitmask = next;
      NativeBridge.instance.sendInput(0, _inputBitmask);
    }
  }

  bool handleGameplayKey(KeyEvent event, {required bool showMenu}) {
    final pressed = event is KeyDownEvent || event is KeyRepeatEvent;
    final released = event is KeyUpEvent;
    if (!pressed && !released) return false;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.f7 && event is KeyDownEvent) {
      triggerShakeOrTouch();
      return true;
    }
    if (key == LogicalKeyboardKey.backspace &&
        !showMenu &&
        !_paused &&
        pressed &&
        !_customKeyMap.containsKey(LogicalKeyboardKey.backspace)) {
      final rewound = NativeBridge.instance.rewindStep();
      showToast(rewound ? 'Rewind' : 'Rewind indisponível');
      return true;
    }

    final customBit = _customKeyMap[key];
    if (customBit != null) {
      setButton(customBit, pressed);
      return true;
    }

    if (coreId == 'ue_wiiu' && key == LogicalKeyboardKey.f6) {
      setButton(JoypadBits.select | (1 << 15), pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.keyW) {
      setButton(JoypadBits.up, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.keyS) {
      setButton(JoypadBits.down, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyA) {
      setButton(JoypadBits.left, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      setButton(JoypadBits.right, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyZ) {
      setButton(JoypadBits.b, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyX) {
      setButton(JoypadBits.a, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyC) {
      setButton(JoypadBits.y, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyV) {
      setButton(JoypadBits.x, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyQ) {
      setButton(JoypadBits.l, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyE) {
      setButton(JoypadBits.r, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.enter) {
      setButton(JoypadBits.start, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.shiftRight) {
      setButton(JoypadBits.select, pressed);
      return true;
    }
    return false;
  }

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

  /// Updates continuous Stylus / Touchscreen pointer state (`x, y` in `-32767..+32767`).
  void setPointer(bool pressed, int x, int y) {
    NativeBridge.instance.setPointer(pressed: pressed, x: x, y: y);
  }

  /// Toggles DS/3DS Lid (Hinge) via `RETRO_DEVICE_ID_JOYPAD_L2`.
  void setLidClosed(bool closed) {
    setButton(JoypadBits.l2, closed);
  }

  /// Holds/releases DS/3DS Microphone blow noise via `RETRO_DEVICE_ID_JOYPAD_L3`.
  void setMicBlow(bool active) {
    setButton(JoypadBits.l3, active);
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

  /// Polls connected controller state and menu combo shortcuts (Select+Start / L3+R3).
  void pollGamepadShortcuts({
    required bool showMenu,
    required VoidCallback onToggleMenu,
    required VoidCallback onCloseMenu,
    required FocusScopeNode menuFocusScope,
    VoidCallback? onSwapDualScreen,
  }) {
    if (_disposed) return;
    _controllerPollCounter++;
    if (_controllerPollCounter >= 40) {
      _controllerPollCounter = 0;
      final connected = NativeBridge.instance.listInputDevices().isNotEmpty;
      if (connected != _physicalControllerConnected) {
        _physicalControllerConnected = connected;
        _safeNotify();
      }
    }

    final state = NativeBridge.instance.pollUiGamepad();
    final selectStart = ((state & (1 << 2)) != 0) && ((state & (1 << 3)) != 0);
    final l3R3 = ((state & (1 << 14)) != 0) && ((state & (1 << 15)) != 0);
    final comboNow = selectStart || l3R3;

    if (comboNow && !_comboHeld) {
      _comboHeld = true;
      _prevPadState = state;
      onToggleMenu();
      return;
    }
    if (!comboNow) {
      _comboHeld = false;
    }
    if (!showMenu) {
      final r3Edge = ((state & JoypadBits.r3) != 0) &&
          ((_prevPadState & JoypadBits.r3) == 0);
      if (r3Edge && !comboNow && onSwapDualScreen != null) {
        onSwapDualScreen();
      }
      _prevPadState = state;
      return;
    }

    bool edge(int bit) =>
        ((state & (1 << bit)) != 0) && ((_prevPadState & (1 << bit)) == 0);
    final up = edge(4);
    final down = edge(5);
    final left = edge(6);
    final right = edge(7);
    final confirm = edge(0);
    final back = edge(8);
    _prevPadState = state;

    if (back) {
      onCloseMenu();
      return;
    }
    if (confirm) {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx != null) Actions.maybeInvoke(ctx, const ActivateIntent());
      return;
    }
    if (up) menuFocusScope.previousFocus();
    if (down) menuFocusScope.nextFocus();
    if (left) menuFocusScope.focusInDirection(TraversalDirection.left);
    if (right) menuFocusScope.focusInDirection(TraversalDirection.right);
  }

  @override
  void dispose() {
    _disposed = true;
    _raTimer?.cancel();
    autoSaveQuickResume();
    NativeBridge.instance.stop();
    _currentFrame?.dispose();
    _currentFrame = null;
    unawaited(videoTexture.dispose());
    super.dispose();
  }
}
