import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/profile/player_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import 'mobile_touch_controls.dart';
import 'widgets/player_hud_overlay.dart';
import 'widgets/player_quick_menu.dart';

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
}

enum AspectMode { original, widescreen, pixelPerfect }

enum FilterMode { crisp, crtScanlines, lcdGrid }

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
  final FocusNode _focusNode = FocusNode();
  final FocusScopeNode _menuFocusScope = FocusScopeNode();
  final DateTime _sessionStartedAt = DateTime.now();
  Ticker? _frameTicker;
  Timer? _raTimer;
  Timer? _padShortcutTimer;
  int _prevPadState = 0;
  bool _comboHeld = false;
  ui.Image? _currentFrame;
  Map<String, dynamic>? _raBanner;
  bool _decodingFrame = false;
  bool _paused = false;
  bool _showMenu = false;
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
  static const MethodChannel _windowChannel =
      MethodChannel('universal_emu/window');
  bool _enteredFullscreenOnBoot = false;
  bool _editingTouchLayout = false;
  bool _showMobileQuickBar = false;
  bool _physicalControllerConnected = false;
  bool? _touchControlsOverride; // null = auto, true = force show, false = force hide
  int _controllerPollCounter = 0;
  Offset? _touchPointerPos;
  DateTime _lastTouchDispatch = DateTime.fromMillisecondsSinceEpoch(0);

  ConsoleBrand get _brand => ConsoleBranding.of(widget.coreId);

  bool get _isTouchScreenConsole {
    final c = widget.coreId.toLowerCase();
    final s = widget.system.toLowerCase();
    return c.contains('melonds') ||
        c.contains('desmume') ||
        c.contains('citra') ||
        c.contains('azahar') ||
        s.contains('nds') ||
        s.contains('3ds') ||
        s.contains('nintendo ds');
  }

  String _statePath(int slot) {
    final safeName =
        widget.gameTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${NativeBridge.instance.savesDir}\\${safeName}_slot$slot.state';
  }

  String _thumbPath(int slot) {
    final safeName =
        widget.gameTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${NativeBridge.instance.savesDir}\\${safeName}_slot$slot.png';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PlayerScreen.isActive = true;
    _showMenu = widget.initialShowMenu;
    if (widget.initialCanSaveState != null) {
      _canSaveState = widget.initialCanSaveState!;
    }
    HardwareKeyboard.instance.addHandler(_onHardwareKeyEvent);
    _physicalControllerConnected =
        NativeBridge.instance.listInputDevices().isNotEmpty;
    _padShortcutTimer = Timer.periodic(
      const Duration(milliseconds: 30),
      (_) => _pollPlayerGamepad(),
    );
    _enterFullscreen();
    _bootEmulation();
    _loadCustomBindings();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (_emulationStarted &&
          _canSaveState &&
          _autoSaveLoad &&
          widget.romPath != null) {
        NativeBridge.instance.saveState(_statePath(0));
      }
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

  Future<void> _loadCustomBindings() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;

      final autoSaveLoad = map['autoSaveLoad'] as bool?;
      final globalAspect = map['globalAspect'] as String?;
      final globalFilter = map['globalFilter'] as String?;
      final playerVolume = (map['playerVolume'] as num?)?.toDouble();
      final rewindEnabled = map['rewindEnabled'] as bool?;
      if (rewindEnabled != null) {
        NativeBridge.instance.setRewindEnabled(rewindEnabled);
      }

      final bindings = map['bindings'] as Map<String, dynamic>?;
      final parsed = <LogicalKeyboardKey, int>{};
      if (bindings != null && bindings.isNotEmpty) {
        for (final entry in bindings.entries) {
          final bit = _buttonNameToBit(entry.key);
          if (bit == null) continue;
          final key = _parseBindingKey(entry.value.toString());
          if (key != null) {
            parsed[key] = bit;
          }
        }
      }

      if (mounted) {
        setState(() {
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
        });
      }
    } catch (_) {}
  }

  Future<void> _savePlayerPreferences() async {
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
    if (!mounted) return true;
    if (expectedSessionId != 0 && _sessionId != expectedSessionId) return true;
    if (result.sessionId != 0 &&
        expectedSessionId != 0 &&
        result.sessionId != expectedSessionId) {
      return true;
    }
    return false;
  }

  Future<void> _saveStateSlot(int slot) async {
    if (!_canSaveState) {
      _showToast(
        'Save states indisponíveis neste motor. O save interno do jogo continua separado.',
      );
      return;
    }
    if (_busySlots.contains(slot)) return;

    final expectedSessionId = _sessionId;
    setState(() => _busySlots.add(slot));
    final path = _statePath(slot);
    final result = widget.onSaveStateOverride != null
        ? await widget.onSaveStateOverride!(path, expectedSessionId)
        : await NativeBridge.instance.saveStateConfirmed(
            path,
            expectedSessionId: expectedSessionId,
          );

    if (_isStaleSessionResponse(result, expectedSessionId)) return;
    setState(() => _busySlots.remove(slot));

    if (!result.isOk) {
      if (result.status == SaveStateStatus.unsupported) {
        setState(() => _canSaveState = false);
      }
      _showToast(_saveStatusMessage(result, isSave: true));
      return;
    }

    // Only update timestamp and thumbnail AFTER confirmed save.
    // Thumbnail failure must NOT invalidate the confirmed save.
    final savedAt = DateTime.now();
    setState(() => _slotSavedAt[slot] = savedAt);

    if (!kIsWeb && _currentFrame != null) {
      try {
        final byteData =
            await _currentFrame!.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final file = File(_thumbPath(slot));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
          await FileImage(file).evict();
          if (mounted && _sessionId == expectedSessionId) {
            setState(() => _thumbVersion++);
          }
        }
      } catch (_) {
        // Thumbnail capture failed, but the save state itself succeeded.
      }
    }
    if (mounted && _sessionId == expectedSessionId) {
      _showToast('Save state salvo no Slot $slot');
    }
  }

  Future<void> _loadStateSlot(int slot) async {
    if (!_canSaveState) {
      _showToast(
        'Save states indisponíveis neste motor. O save interno do jogo continua separado.',
      );
      return;
    }
    if (_busySlots.contains(slot)) return;

    final expectedSessionId = _sessionId;
    setState(() => _busySlots.add(slot));
    final path = _statePath(slot);
    final result = widget.onLoadStateOverride != null
        ? await widget.onLoadStateOverride!(path, expectedSessionId)
        : await NativeBridge.instance.loadStateConfirmed(
            path,
            expectedSessionId: expectedSessionId,
          );

    if (_isStaleSessionResponse(result, expectedSessionId)) return;
    setState(() => _busySlots.remove(slot));

    if (!result.isOk) {
      if (result.status == SaveStateStatus.unsupported) {
        setState(() => _canSaveState = false);
      }
      _showToast(_saveStatusMessage(result, isSave: false));
      return;
    }

    _showToast('Slot $slot carregado');
  }

  void _onFrameTick(Duration _) {
    if (_paused || _decodingFrame || !mounted) return;
    final frame = NativeBridge.instance.pollFrame();
    if (frame != null) {
      updateFramebuffer(frame.rgba, frame.width, frame.height);
    }
  }

  Future<void> _bootEmulation() async {
    final corePath = widget.corePath;
    final romPath = widget.romPath;
    if (corePath == null || romPath == null) {
      _statusMessage =
          'Modo Preview (adicione um arquivo de ROM real para jogar)';
      return;
    }

    _statusMessage = 'Iniciando ${_brand.deviceCode}...';
    if (widget.system.isNotEmpty) {
      NativeBridge.instance.setNextSystem(widget.system);
    }
    final (code: code, message: message) =
        await NativeBridge.instance.startEmulation(
      corePath: corePath,
      romPath: romPath,
    );

    if (!mounted) return;
    if (code != 0) {
      setState(() {
        _statusMessage = message ??
            (widget.coreId == 'ue_wiiu' || widget.coreId == 'cemu'
                ? 'Falha ao iniciar o Cemu. Verifique o jogo e o suporte a OpenGL 4.5.'
                : 'Não foi possível iniciar o jogo (código $code).\nVerifique se o core está baixado e se a BIOS/firmware necessária está em:\n${NativeBridge.instance.biosDir}');
      });
      return;
    }

    _emulationStarted = true;
    final sessionId = NativeBridge.instance.currentSessionId();
    final canSave =
        widget.initialCanSaveState ?? NativeBridge.instance.canSaveState();
    setState(() {
      _sessionId = sessionId;
      _canSaveState = canSave;
    });

    _frameTicker?.dispose();
    _frameTicker = createTicker(_onFrameTick)..start();
    _raTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _pollRetroAchievements();
    });

    Future<void>.delayed(const Duration(milliseconds: 350), () async {
      if (!mounted ||
          !_autoSaveLoad ||
          !_canSaveState ||
          widget.romPath == null ||
          _sessionId != sessionId) {
        return;
      }
      if (!kIsWeb && File(_statePath(0)).existsSync()) {
        final res = await NativeBridge.instance.loadStateConfirmed(
          _statePath(0),
          expectedSessionId: sessionId,
        );
        if (!_isStaleSessionResponse(res, sessionId) && res.isOk) {
          _showToast('Quick Resume carregado');
        }
      }
    });
  }

  void _autoSaveQuickResume() {
    if (_autoSaveLoad &&
        _canSaveState &&
        _emulationStarted &&
        !_autoSavedOnExit &&
        widget.romPath != null) {
      _autoSavedOnExit = true;
      NativeBridge.instance.saveState(_statePath(0));
    }
  }

  void _showToast(String msg) {
    setState(() => _toastMessage = msg);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted && _toastMessage == msg) {
        setState(() => _toastMessage = null);
      }
    });
  }

  Future<void> _pollRetroAchievements() async {
    if (!mounted) return;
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
          gameTitle: widget.gameTitle,
          points: points,
          hardcore: hardcore,
        );
        if (!mounted) return;
        _showRaBanner({
          'title': title,
          'description': desc,
          'points': points,
          'hardcore': hardcore,
          'xp': xp,
        });
      } else if (kind == 'game_completed') {
        _showToast('Jogo Masterizado no RetroAchievements!');
      } else if (kind == 'disconnected' || kind == 'reconnected') {
        final msg = (ev['message'] as String?) ?? '';
        if (msg.isNotEmpty) _showToast(msg);
      }
    }
  }

  void _showRaBanner(Map<String, dynamic> banner) {
    setState(() => _raBanner = banner);
    Future<void>.delayed(const Duration(milliseconds: 4500), () {
      if (mounted && identical(_raBanner, banner)) {
        setState(() => _raBanner = null);
      }
    });
  }

  void _openAchievementsModal() {
    final summary = NativeBridge.instance.raGameSummary();
    showDialog<void>(
      context: context,
      builder: (_) => PlayerAchievementsDialog(
        summary: summary,
        raConnected: PlayerProfileStore.instance.raConnected,
      ),
    );
  }

  void _setButton(int bit, bool pressed) {
    final next = pressed ? (_inputBitmask | bit) : (_inputBitmask & ~bit);
    if (next != _inputBitmask) {
      _inputBitmask = next;
      NativeBridge.instance.sendInput(0, _inputBitmask);
    }
  }

  bool _onHardwareKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    return _handleKeyEvent(event);
  }

  bool _handleKeyEvent(KeyEvent event) {
    final pressed = event is KeyDownEvent || event is KeyRepeatEvent;
    final released = event is KeyUpEvent;
    if (!pressed && !released) return false;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      setState(() => _showMenu = !_showMenu);
      return true;
    }
    if (key == LogicalKeyboardKey.f7 && event is KeyDownEvent) {
      NativeBridge.instance.triggerShakeOrTouch(shake: true, touch: true);
      _showToast('Agitar Controle (Shake) / Toque enviado');
      return true;
    }
    if (key == LogicalKeyboardKey.backspace &&
        !_showMenu &&
        !_paused &&
        pressed &&
        !_customKeyMap.containsKey(LogicalKeyboardKey.backspace)) {
      final rewound = NativeBridge.instance.rewindStep();
      _showToast(rewound ? 'Rewind' : 'Rewind indisponível');
      return true;
    }

    final customBit = _customKeyMap[key];
    if (customBit != null) {
      _setButton(customBit, pressed);
      return true;
    }

    if (widget.coreId == 'ue_wiiu' && key == LogicalKeyboardKey.f6) {
      _setButton(JoypadBits.select | (1 << 15), pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.keyW) {
      _setButton(JoypadBits.up, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.keyS) {
      _setButton(JoypadBits.down, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyA) {
      _setButton(JoypadBits.left, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      _setButton(JoypadBits.right, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyZ) {
      _setButton(JoypadBits.b, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyX) {
      _setButton(JoypadBits.a, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyC) {
      _setButton(JoypadBits.y, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyV) {
      _setButton(JoypadBits.x, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyQ) {
      _setButton(JoypadBits.l, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyE) {
      _setButton(JoypadBits.r, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.enter) {
      _setButton(JoypadBits.start, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.shiftRight) {
      _setButton(JoypadBits.select, pressed);
      return true;
    }
    return false;
  }

  void updateFramebuffer(Uint8List rgbaBytes, int width, int height) {
    if (_decodingFrame) return;
    _decodingFrame = true;
    try {
      ui.decodeImageFromPixels(
        rgbaBytes,
        width,
        height,
        ui.PixelFormat.rgba8888,
        (ui.Image img) {
          _decodingFrame = false;
          if (!mounted) {
            img.dispose();
            return;
          }
          final prev = _currentFrame;
          setState(() => _currentFrame = img);
          if (prev != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) => prev.dispose());
          }
        },
      );
    } catch (_) {
      _decodingFrame = false;
    }
  }

  double get _aspectValue {
    switch (_aspect) {
      case AspectMode.original:
        return const {'ue_wiiu', 'ue_ps3', 'ue_vita', 'ue_switch'}
                .contains(widget.coreId)
            ? 16 / 9
            : 4 / 3;
      case AspectMode.widescreen:
        return 16 / 9;
      case AspectMode.pixelPerfect:
        return 1.25;
    }
  }

  void _pollPlayerGamepad() {
    if (!mounted) return;
    _controllerPollCounter++;
    if (_controllerPollCounter >= 40) {
      _controllerPollCounter = 0;
      final connected = NativeBridge.instance.listInputDevices().isNotEmpty;
      if (connected != _physicalControllerConnected && mounted) {
        setState(() => _physicalControllerConnected = connected);
      }
    }
    final state = NativeBridge.instance.pollUiGamepad();
    final selectStart = ((state & (1 << 2)) != 0) && ((state & (1 << 3)) != 0);
    final l3R3 = ((state & (1 << 14)) != 0) && ((state & (1 << 15)) != 0);
    final comboNow = selectStart || l3R3;

    if (comboNow && !_comboHeld) {
      _comboHeld = true;
      _prevPadState = state;
      setState(() => _showMenu = !_showMenu);
      if (_showMenu) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _menuFocusScope.requestFocus();
            _menuFocusScope.nextFocus();
          }
        });
      }
      return;
    }
    if (!comboNow) {
      _comboHeld = false;
    }

    if (!_showMenu) {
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
      setState(() => _showMenu = false);
      return;
    }
    if (confirm) {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx != null) {
        Actions.maybeInvoke(ctx, const ActivateIntent());
      }
      return;
    }
    if (up) _menuFocusScope.previousFocus();
    if (down) _menuFocusScope.nextFocus();
    if (left) _menuFocusScope.focusInDirection(TraversalDirection.left);
    if (right) _menuFocusScope.focusInDirection(TraversalDirection.right);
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
    _raTimer?.cancel();
    _autoSaveQuickResume();
    NativeBridge.instance.stop();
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
    _currentFrame?.dispose();
    _currentFrame = null;
    super.dispose();
  }

  void _dispatchCanvasTouch(Offset localPos, {bool immediate = false}) {
    final now = DateTime.now();
    if (!immediate &&
        now.difference(_lastTouchDispatch).inMilliseconds < 16) {
      return;
    }
    _lastTouchDispatch = now;
    NativeBridge.instance.triggerShakeOrTouch(shake: false, touch: true);
    setState(() => _touchPointerPos = localPos);
  }

  void _clearCanvasTouch() {
    if (_touchPointerPos != null) {
      setState(() => _touchPointerPos = null);
    }
  }

  void _exitPlayer() {
    _autoSaveQuickResume();
    final secs = DateTime.now().difference(_sessionStartedAt).inSeconds;
    Navigator.of(context).pop(secs);
  }

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (!_paused) _showMenu = false;
    });
    if (_paused) {
      NativeBridge.instance.pause();
      _showToast('Jogo pausado');
    } else {
      NativeBridge.instance.resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final platform = Theme.of(context).platform;
    final isMobile = platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        screenSize.shortestSide < 650;
    final brand = _brand;

    final isWidescreenFill = _aspect == AspectMode.widescreen;
    final frame = _currentFrame;
    final isLowResPixelArt =
        frame != null && (frame.width < 480 || frame.height < 360);
    final gameViewport = Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (frame != null)
            RawImage(
              image: frame,
              fit: isWidescreenFill ? BoxFit.fill : BoxFit.contain,
              filterQuality:
                  (_aspect == AspectMode.pixelPerfect || isLowResPixelArt)
                      ? FilterQuality.none
                      : FilterQuality.high,
            )
          else
            PlayerViewportPlaceholder(
              brand: brand,
              gameTitle: widget.gameTitle,
              emulationStarted: _emulationStarted,
              statusMessage: _statusMessage,
            ),
          if (_filter == FilterMode.crtScanlines)
            const IgnorePointer(
              child: CustomPaint(painter: PlayerScanlinePainter()),
            ),
          if (_filter == FilterMode.lcdGrid)
            const IgnorePointer(
              child: CustomPaint(painter: PlayerLcdGridPainter()),
            ),
          if (_isTouchScreenConsole && _touchPointerPos != null)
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

    final showVirtualControls = isMobile &&
        (_editingTouchLayout ||
            (_touchControlsOverride ?? !_physicalControllerConnected));

    final canvasWidget = _isTouchScreenConsole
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
                      aspectRatio: (_currentFrame != null &&
                              _currentFrame!.height > 0 &&
                              _aspect == AspectMode.original)
                          ? (_currentFrame!.width / _currentFrame!.height)
                          : _aspectValue,
                      child: canvasWidget,
                    ),
                  ),
            if (showVirtualControls)
              MobileTouchControls(
                brand: brand,
                coreId: widget.coreId,
                system: widget.system,
                isEditing: _editingTouchLayout,
                onExitEditor: () {
                  setState(() => _editingTouchLayout = false);
                  _showToast('Layout touch salvo');
                },
                onButton: _setButton,
              ),
            if (isMobile && !_showMenu && !_editingTouchLayout)
              PlayerMobileQuickBar(
                brand: brand,
                expanded: _showMobileQuickBar,
                canSaveState: _canSaveState,
                speed: _speed,
                onExpand: () => setState(() => _showMobileQuickBar = true),
                onCollapse: () => setState(() => _showMobileQuickBar = false),
                onQuickSave: () {
                  setState(() => _showMobileQuickBar = false);
                  _saveStateSlot(1);
                },
                onQuickLoad: () {
                  setState(() => _showMobileQuickBar = false);
                  _loadStateSlot(1);
                },
                onToggleSpeed: () {
                  final next = _speed > 1.0 ? 1.0 : 2.0;
                  setState(() => _speed = next);
                  NativeBridge.instance.setFastForward(next);
                  _showToast('Velocidade ${next.toInt()}x');
                },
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
            if (_speed > 1.0)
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
                            _speed == _speed.roundToDouble()
                                ? '${_speed.toInt()}x'
                                : '${_speed.toStringAsFixed(1)}x',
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
            if (_raBanner != null) PlayerAchievementBanner(banner: _raBanner!),
            if (_toastMessage != null)
              PlayerToastBanner(brand: brand, message: _toastMessage!),
            if (_showMenu)
              PlayerQuickMenu(
                brand: brand,
                gameTitle: widget.gameTitle,
                isMobile: isMobile,
                menuFocusScope: _menuFocusScope,
                paused: _paused,
                canSaveState: _canSaveState,
                busySlots: _busySlots,
                slotSavedAt: _slotSavedAt,
                thumbVersion: _thumbVersion,
                thumbPathForSlot: _thumbPath,
                showVirtualControls: showVirtualControls,
                aspect: _aspect,
                filter: _filter,
                volume: _volume,
                speed: _speed,
                discs: widget.discs,
                activeDisc: _activeDisc,
                onClose: () => setState(() => _showMenu = false),
                onTogglePause: _togglePause,
                onReset: () {
                  NativeBridge.instance.reset();
                  _showToast('Console reiniciado');
                },
                onShakeOrTouch: () {
                  NativeBridge.instance
                      .triggerShakeOrTouch(shake: true, touch: true);
                  _showToast('Agitar Controle (Shake) / Toque enviado');
                },
                onOpenAchievements: _openAchievementsModal,
                onEditTouchLayout: () {
                  setState(() {
                    _showMenu = false;
                    _touchControlsOverride = true;
                    _editingTouchLayout = true;
                  });
                },
                onToggleVirtualControls: () {
                  setState(() {
                    final currentlyVisible = _touchControlsOverride ??
                        !_physicalControllerConnected;
                    _touchControlsOverride = !currentlyVisible;
                  });
                },
                onSaveSlot: _saveStateSlot,
                onLoadSlot: _loadStateSlot,
                onAspectChanged: (mode) {
                  setState(() => _aspect = mode);
                  _savePlayerPreferences();
                },
                onFilterChanged: (mode) {
                  setState(() => _filter = mode);
                  _savePlayerPreferences();
                },
                onVolumeChanged: (v) {
                  setState(() => _volume = v);
                  NativeBridge.instance.setVolume(v);
                },
                onVolumeChangeEnd: _savePlayerPreferences,
                onSpeedChanged: (v) {
                  setState(() => _speed = v);
                  NativeBridge.instance.setFastForward(v);
                  _showToast('Velocidade ${v.toInt()}x');
                },
                onSelectDisc: (i) {
                  setState(() => _activeDisc = i);
                  NativeBridge.instance.swapDisc(i);
                  _showToast('${widget.discs[i]} inserido');
                },
                onExitPlayer: _exitPlayer,
              ),
          ],
        ),
      ),
    );
  }
}
