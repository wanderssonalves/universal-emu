import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart'
    show EventChannel, MethodChannel, PlatformException;

import '../../features/library/rom_archive.dart';

part 'native_bridge_cores.dart';
part 'native_bridge_ffi_types.dart';
part 'native_bridge_ra.dart';
part 'native_bridge_storage.dart';

/// Ponte FFI nativa (`dart:ffi`) para carregar `bridge.dll` (Windows) ou `libbridge.so` (Android/Linux).
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  int _frameBufCap = _kInitialFrameBufCap;

  DynamicLibrary? _lib;
  bool _initialized = false;
  int _lastFrameId = 0;
  Pointer<Uint8>? _frameBuf;
  Pointer<Uint32>? _outW;
  Pointer<Uint32>? _outH;

  Future<void> _sessionQueue = Future<void>.value();
  _EmuVoidDart? _pause;
  _EmuVoidDart? _resume;
  _EmuVoidDart? _reset;
  _EmuSendInputDart? _sendInput;
  _EmuSendAnalogDart? _sendAnalog;
  _EmuPollRumbleDart? _pollRumble;
  _EmuSetFloatDart? _setVolume;
  _EmuSetFloatDart? _setFastForward;
  _EmuIntVoidDart? _rewindStep;
  _EmuIntFromIntDart? _setRewindEnabled;
  _EmuSwapDiscDart? _swapDisc;
  _EmuSetSwitchModeDart? _setSwitchMode;
  _EmuTriggerShakeDart? _triggerShakeOrTouch;
  _EmuSetPointerDart? _setPointer;
  _EmuSetHwAccelDart? _setHwAccel;
  _EmuListInputDevicesDart? _listInputDevices;
  _EmuPollPortGamepadDart? _pollPortGamepad;
  _EmuPollPortSticksDart? _pollPortSticks;
  _EmuPollStandaloneSessionDart? _pollStandaloneSession;
  _EmuGetPlayerAssignmentsDart? _getPlayerAssignments;
  _EmuSetPlayerAssignmentDart? _setPlayerAssignment;
  _EmuSetCoreResolutionDart? _setCoreResolution;
  _EmuRaReadDart? _getCoreOptionsJson;
  _EmuTwoStrIntDart? _setCoreOption;
  _EmuIntVoidDart? _cheatReset;
  _EmuCheatSetDart? _cheatSet;
  _EmuRaReadDart? _getRecentLogs;
  _EmuLogMessageDart? _logMessage;
  _EmuPathVoidDart? _saveState;
  _EmuPathVoidDart? _loadState;
  _EmuIntVoidDart? _canSaveState;
  _EmuU64VoidDart? _currentSessionId;
  _EmuCopyFrameDart? _copyFrame;
  _EmuTwoStrIntDart? _isCoreInstalled;
  _EmuTwoStrIntDart? _removeCore;
  _EmuTwoStrIntDart? _validateBios;
  _EmuPathVoidDart? _raSetNextSystem;
  _EmuVoidDart? _raLogout;
  _EmuSetIntDart? _raSetHardcore;
  _EmuRaReadDart? _raUserInfo;
  _EmuRaReadDart? _raGameSummary;
  _EmuRaReadDart? _raPollEvents;
  _EmuTwoStrIntDart? _launchStandalone;
  _EmuPollGamepadDart? _pollUiGamepad;
  _EmuPollUiSticksDart? _pollUiSticks;
  Pointer<Float>? _stickBuf;
  Pointer<Uint16>? _rumbleStrongBuf;
  Pointer<Uint16>? _rumbleWeakBuf;

  static const MethodChannel _kAndroidGamepadChannel =
      MethodChannel('universal_emu/android_gamepad');
  static const EventChannel _kAndroidGamepadEventsChannel =
      EventChannel('universal_emu/android_gamepad_events');

  Stream<Map<String, dynamic>>? _androidImportProgressStream;
  Stream<Map<String, dynamic>>? _androidGamepadEventsStream;
  String? _androidDataDir;
  String? _androidNativeLibDir;

  bool get isAvailable {
    _ensureLoaded();
    return _lib != null;
  }

  static DynamicLibrary? _openLibrary() {
    if (Platform.isWindows) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final fullPath = '$exeDir${Platform.pathSeparator}bridge.dll';
      if (File(fullPath).existsSync()) {
        return DynamicLibrary.open(fullPath);
      }
      return DynamicLibrary.open('bridge.dll');
    } else if (Platform.isLinux) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final sep = Platform.pathSeparator;
      final candidates = <String>[
        '$exeDir${sep}libbridge.so',
        '$exeDir${sep}lib${sep}libbridge.so',
      ];
      for (final path in candidates) {
        if (File(path).existsSync()) {
          return DynamicLibrary.open(path);
        }
      }
      return DynamicLibrary.open('libbridge.so');
    } else if (Platform.isAndroid) {
      return DynamicLibrary.open('libbridge.so');
    } else if (Platform.isMacOS) {
      return DynamicLibrary.open('libbridge.dylib');
    }
    return null;
  }

  void _ensureLoaded() {
    if (_initialized) return;
    _initialized = true;

    try {
      _lib = _openLibrary();
    } catch (e) {
      stderr.writeln('[bridge] falha ao abrir a biblioteca nativa: $e');
      _lib = null;
      return;
    }
    final lib = _lib;
    if (lib == null) {
      stderr.writeln('[bridge] biblioteca nativa indisponivel (bridge.dll ausente?)');
      return;
    }

    // Entrada/controle primeiro: um simbolo opcional ausente nas secoes de
    // RetroAchievements/Switch nao pode desabilitar o controle silenciosamente.
    try {
      _pollUiGamepad = lib.lookupFunction<_EmuPollGamepadNative,
          _EmuPollGamepadDart>('emu_poll_ui_gamepad');
      _pollUiSticks = lib.lookupFunction<_EmuPollUiSticksNative,
          _EmuPollUiSticksDart>('emu_poll_ui_sticks');
    } catch (e) {
      stderr.writeln('[bridge] simbolos de controle indisponiveis: $e');
    }

    try {
      _pause = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_pause');
      _resume = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_resume');
      _reset = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_reset');
      _sendInput = lib.lookupFunction<_EmuSendInputNative, _EmuSendInputDart>(
          'emu_send_input');
      _setVolume = lib.lookupFunction<_EmuSetFloatNative, _EmuSetFloatDart>(
          'emu_set_volume');
      _setFastForward =
          lib.lookupFunction<_EmuSetFloatNative, _EmuSetFloatDart>(
              'emu_set_fast_forward');
      _swapDisc = lib.lookupFunction<_EmuSwapDiscNative, _EmuSwapDiscDart>(
          'emu_swap_disc');
      _saveState = lib.lookupFunction<_EmuPathVoidNative, _EmuPathVoidDart>(
          'emu_save_state');
      _loadState = lib.lookupFunction<_EmuPathVoidNative, _EmuPathVoidDart>(
          'emu_load_state');
      _copyFrame = lib.lookupFunction<_EmuCopyFrameNative, _EmuCopyFrameDart>(
          'emu_copy_frame');
      _isCoreInstalled =
          lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>(
              'emu_is_core_installed');
      _removeCore = lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>(
          'emu_remove_core');
      _validateBios =
          lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>(
              'emu_validate_bios');
      _launchStandalone =
          lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>(
              'emu_launch_standalone');

      _frameBuf = calloc<Uint8>(_frameBufCap);
      _outW = calloc<Uint32>(1);
      _outH = calloc<Uint32>(1);
      _stickBuf = calloc<Float>(4);
      _rumbleStrongBuf = calloc<Uint16>(1);
      _rumbleWeakBuf = calloc<Uint16>(1);
    } catch (e) {
      stderr.writeln('[bridge] falha ao carregar simbolos essenciais: $e');
      _lib = null;
      return;
    }

    // Simbolos opcionais: a ausencia de cada um nao derruba o restante.
    try {
      _canSaveState = lib.lookupFunction<_EmuIntVoidNative, _EmuIntVoidDart>(
          'emu_can_save_state');
      _currentSessionId =
          lib.lookupFunction<_EmuU64VoidNative, _EmuU64VoidDart>(
              'emu_current_session_id');
    } catch (_) {
      _canSaveState = null;
      _currentSessionId = null;
    }

    try {
      _setSwitchMode =
          lib.lookupFunction<_EmuSetSwitchModeNative, _EmuSetSwitchModeDart>(
              'emu_set_switch_mode');
      _triggerShakeOrTouch =
          lib.lookupFunction<_EmuTriggerShakeNative, _EmuTriggerShakeDart>(
              'emu_trigger_shake_or_touch');
      try {
        _setPointer = lib.lookupFunction<_EmuSetPointerNative, _EmuSetPointerDart>(
            'emu_set_pointer');
      } catch (_) {
        _setPointer = null;
      }
      _setHwAccel = lib.lookupFunction<_EmuSetHwAccelNative, _EmuSetHwAccelDart>(
          'emu_set_hw_accel');
      _listInputDevices = lib.lookupFunction<_EmuListInputDevicesNative,
          _EmuListInputDevicesDart>('emu_list_input_devices');
      _pollPortGamepad = lib.lookupFunction<_EmuPollPortGamepadNative,
          _EmuPollPortGamepadDart>('emu_poll_port_gamepad');
      _pollPortSticks = lib.lookupFunction<_EmuPollPortSticksNative,
          _EmuPollPortSticksDart>('emu_poll_port_sticks');
    } catch (_) {
      _setSwitchMode = null;
      _triggerShakeOrTouch = null;
      _listInputDevices = null;
      _pollPortGamepad = null;
      _pollPortSticks = null;
    }

    try {
      _pollStandaloneSession = lib.lookupFunction<
          _EmuPollStandaloneSessionNative,
          _EmuPollStandaloneSessionDart>('emu_poll_standalone_session');
    } catch (_) {
      _pollStandaloneSession = null;
    }

    try {
      _getPlayerAssignments = lib.lookupFunction<_EmuGetPlayerAssignmentsNative,
          _EmuGetPlayerAssignmentsDart>('emu_get_player_assignments');
      _setPlayerAssignment = lib.lookupFunction<_EmuSetPlayerAssignmentNative,
          _EmuSetPlayerAssignmentDart>('emu_set_player_assignment');
    } catch (_) {
      _getPlayerAssignments = null;
      _setPlayerAssignment = null;
    }

    try {
      _setCoreResolution = lib.lookupFunction<_EmuSetCoreResolutionNative,
          _EmuSetCoreResolutionDart>('emu_set_core_resolution');
    } catch (_) {
      _setCoreResolution = null;
    }

    try {
      if (lib.providesSymbol('emu_get_core_options_json')) {
        _getCoreOptionsJson =
            lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>(
          'emu_get_core_options_json',
        );
      }
    } catch (_) {
      _getCoreOptionsJson = null;
    }

    try {
      if (lib.providesSymbol('emu_set_core_option')) {
        _setCoreOption =
            lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>(
          'emu_set_core_option',
        );
      }
    } catch (_) {
      _setCoreOption = null;
    }

    try {
      if (lib.providesSymbol('emu_cheat_reset')) {
        _cheatReset = lib.lookupFunction<_EmuIntVoidNative, _EmuIntVoidDart>(
          'emu_cheat_reset',
        );
      }
    } catch (_) {
      _cheatReset = null;
    }

    try {
      if (lib.providesSymbol('emu_cheat_set')) {
        _cheatSet = lib.lookupFunction<_EmuCheatSetNative, _EmuCheatSetDart>(
          'emu_cheat_set',
        );
      }
    } catch (_) {
      _cheatSet = null;
    }

    try {
      if (lib.providesSymbol('emu_get_recent_logs')) {
        _getRecentLogs = lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>(
          'emu_get_recent_logs',
        );
      }
    } catch (_) {
      _getRecentLogs = null;
    }

    try {
      if (lib.providesSymbol('emu_log_message')) {
        _logMessage =
            lib.lookupFunction<_EmuLogMessageNative, _EmuLogMessageDart>(
          'emu_log_message',
        );
      }
    } catch (_) {
      _logMessage = null;
    }

    try {
      _rewindStep = lib.lookupFunction<_EmuIntVoidNative, _EmuIntVoidDart>(
          'emu_rewind_step');
    } catch (_) {
      _rewindStep = null;
    }

    try {
      _setRewindEnabled = lib.lookupFunction<_EmuIntFromIntNative,
          _EmuIntFromIntDart>('emu_set_rewind_enabled');
    } catch (_) {
      _setRewindEnabled = null;
    }

    try {
      _sendAnalog = lib.lookupFunction<_EmuSendAnalogNative,
          _EmuSendAnalogDart>('emu_send_analog');
    } catch (_) {
      _sendAnalog = null;
    }

    try {
      _pollRumble = lib.lookupFunction<_EmuPollRumbleNative,
          _EmuPollRumbleDart>('emu_poll_rumble');
    } catch (_) {
      _pollRumble = null;
    }

    try {
      _raSetNextSystem =
          lib.lookupFunction<_EmuPathVoidNative, _EmuPathVoidDart>(
              'emu_ra_set_next_system');
      _raLogout =
          lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_ra_logout');
      _raSetHardcore = lib.lookupFunction<_EmuSetIntNative, _EmuSetIntDart>(
          'emu_ra_set_hardcore');
      _raUserInfo = lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>(
          'emu_ra_user_info');
      _raGameSummary = lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>(
          'emu_ra_game_summary');
      _raPollEvents = lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>(
          'emu_ra_poll_events');
    } catch (e) {
      stderr.writeln('[bridge] simbolos de RetroAchievements indisponiveis: $e');
    }
  }

  /// Lê as atribuições persistidas de controle por jogador (porta 0..3 -> nome do dispositivo).
  Map<int, String> getPlayerAssignments() {
    _ensureLoaded();
    final fn = _getPlayerAssignments;
    if (fn == null) return const {};
    final buf = calloc<Uint8>(_kPlayerAssignmentsBufCap);
    try {
      final len = fn(buf, _kPlayerAssignmentsBufCap);
      if (len <= 0) return const {};
      final raw =
          utf8.decode(buf.asTypedList(len), allowMalformed: true).trim();
      if (raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      final result = <int, String>{};
      if (decoded is Map) {
        decoded.forEach((key, value) {
          final port = int.tryParse(key.toString());
          if (port != null && value is String && value.isNotEmpty) {
            result[port] = value;
          }
        });
      } else if (decoded is List) {
        for (var i = 0; i < decoded.length; i++) {
          final item = decoded[i];
          if (item is String && item.isNotEmpty) {
            result[i] = item;
          } else if (item is Map) {
            final port = (item['port'] as num?)?.toInt();
            final name =
                (item['device_name'] ?? item['device'] ?? item['name'])
                    as String?;
            if (port != null && name != null && name.isNotEmpty) {
              result[port] = name;
            }
          }
        }
      }
      return result;
    } catch (_) {
      return const {};
    } finally {
      calloc.free(buf);
    }
  }

  /// Salva a atribuição de controle de um jogador (porta 0..3 -> nome do dispositivo).
  bool setPlayerAssignment(int port, String deviceName) {
    _ensureLoaded();
    final fn = _setPlayerAssignment;
    if (fn == null) return false;
    final namePtr = deviceName.toNativeUtf8();
    try {
      return fn(port, namePtr) == 0;
    } finally {
      calloc.free(namePtr);
    }
  }

  // Serializa abertura e fechamento, inclusive se o jogador sair durante o boot.
  Future<({int code, String? message})> startEmulation({
    required String corePath,
    required String romPath,
  }) {
    _ensureLoaded();
    _lastFrameId = 0;
    final system = biosDir;
    final saves = savesDir;
    final result = _sessionQueue
        .then(
          (_) => Isolate.run(
            () => _startCore(corePath, romPath, system, saves),
          ),
        )
        .catchError(
          (Object error) =>
              (code: -1, message: 'Falha ao abrir a bridge: $error'),
        );
    _sessionQueue = result.then<void>((_) {});
    return result;
  }

  static ({int code, String? message}) _startCore(
    String corePath,
    String romPath,
    String system,
    String saves,
  ) {
    final lib = _openLibrary();
    if (lib == null) {
      return (code: -1, message: 'Bridge de emulação indisponível.');
    }
    final corePtr = corePath.toNativeUtf8();
    final romPtr = romPath.toNativeUtf8();
    final sysPtr = system.toNativeUtf8();
    final savPtr = saves.toNativeUtf8();
    final messagePtr = calloc<Uint8>(_kStartErrorBufCap);
    try {
      if (lib.providesSymbol('emu_start_with_error')) {
        final fn = lib.lookupFunction<_EmuStartWithErrorNative,
            _EmuStartWithErrorDart>('emu_start_with_error');
        final code = fn(
          corePtr,
          romPtr,
          sysPtr,
          savPtr,
          messagePtr,
          _kStartErrorBufCap,
        );
        final message = messagePtr.cast<Utf8>().toDartString();
        return (code: code, message: message.isEmpty ? null : message);
      }
      final fn =
          lib.lookupFunction<_EmuStartNative, _EmuStartDart>('emu_start');
      return (code: fn(corePtr, romPtr, sysPtr, savPtr), message: null);
    } finally {
      calloc.free(corePtr);
      calloc.free(romPtr);
      calloc.free(sysPtr);
      calloc.free(savPtr);
      calloc.free(messagePtr);
    }
  }

  void stop() {
    _ensureLoaded();
    if (_lib == null) return;
    _sessionQueue = _sessionQueue
        .then((_) => Isolate.run(_stopCore))
        .catchError((Object error) => stderr.writeln(error));
    _lastFrameId = 0;
  }

  static void _stopCore() {
    final lib = _openLibrary();
    lib?.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_stop')();
  }

  void pause() {
    _ensureLoaded();
    _pause?.call();
  }

  void resume() {
    _ensureLoaded();
    _resume?.call();
  }

  void reset() {
    _ensureLoaded();
    _reset?.call();
  }

  void sendInput(int port, int bitmask) {
    _ensureLoaded();
    _sendInput?.call(port, bitmask);
  }

  /// Envia os eixos analógicos normalizados (`-1.0..1.0`) para a porta informada.
  bool sendAnalog(int port, double lx, double ly, double rx, double ry) {
    _ensureLoaded();
    final fn = _sendAnalog;
    if (fn == null) return false;
    return fn(port, lx, ly, rx, ry) == 0;
  }

  /// Lê o estado atual de rumble (`strong`, `weak` em `0..65535`) solicitado pelo core.
  ({int strong, int weak})? pollRumble(int port) {
    _ensureLoaded();
    final fn = _pollRumble;
    final strongPtr = _rumbleStrongBuf;
    final weakPtr = _rumbleWeakBuf;
    if (fn == null || strongPtr == null || weakPtr == null) return null;
    if (fn(port, strongPtr, weakPtr) != 0) return null;
    return (strong: strongPtr.value, weak: weakPtr.value);
  }

  /// Stream de eventos de controles físicos no Android (`input` e `devices`).
  /// Retorna stream vazia em plataformas não-Android.
  Stream<Map<String, dynamic>> get androidGamepadEvents {
    if (!Platform.isAndroid) {
      return const Stream<Map<String, dynamic>>.empty();
    }
    return _androidGamepadEventsStream ??= _kAndroidGamepadEventsChannel
        .receiveBroadcastStream()
        .map<Map<String, dynamic>>((dynamic event) {
      if (event is Map) {
        return event.map<String, dynamic>(
          (dynamic key, dynamic value) => MapEntry(key.toString(), value),
        );
      }
      return const <String, dynamic>{};
    });
  }

  /// Lista controles físicos conectados no Android (`port`, `deviceId`, `name`, ...).
  Future<List<Map<String, dynamic>>> listAndroidGamepads() async {
    if (!Platform.isAndroid) return const <Map<String, dynamic>>[];
    try {
      final raw = await _kAndroidGamepadChannel
          .invokeListMethod<dynamic>('listDevices');
      if (raw == null) return const <Map<String, dynamic>>[];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => m.map<String, dynamic>(
              (dynamic k, dynamic v) => MapEntry(k.toString(), v),
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  /// Ajusta a deadzone dos analógicos de controles físicos no Android (`0.0..0.95`).
  Future<bool> setAndroidGamepadDeadzone(double deadzone) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _kAndroidGamepadChannel.invokeMethod<bool>(
        'setDeadzone',
        <String, dynamic>{'deadzone': deadzone},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Aplica rumble (`0..65535`) ao controle físico Android da porta informada.
  Future<bool> setAndroidRumble(
    int port,
    int strong,
    int weak, {
    bool fallbackToDeviceVibrator = true,
  }) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _kAndroidGamepadChannel.invokeMethod<bool>(
        'setRumble',
        <String, dynamic>{
          'port': port,
          'strong': strong.clamp(0, 65535),
          'weak': weak.clamp(0, 65535),
          'fallbackToDeviceVibrator': fallbackToDeviceVibrator,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  int pollUiGamepad() {
    _ensureLoaded();
    return _pollUiGamepad?.call() ?? 0;
  }

  (double lx, double ly, double rx, double ry) pollUiSticks() {
    _ensureLoaded();
    final fn = _pollUiSticks;
    final buf = _stickBuf;
    if (fn == null || buf == null) return (0.0, 0.0, 0.0, 0.0);
    final ok = fn(buf, buf + 1, buf + 2, buf + 3);
    if (ok == 0) return (0.0, 0.0, 0.0, 0.0);
    return (buf[0], buf[1], buf[2], buf[3]);
  }

  void setVolume(double volume) {
    _ensureLoaded();
    _setVolume?.call(volume);
  }

  void setFastForward(double multiplier) {
    _ensureLoaded();
    _setFastForward?.call(multiplier);
  }

  /// Executa um passo de rewind (restaura o snapshot anterior no ring buffer).
  bool rewindStep() {
    _ensureLoaded();
    final fn = _rewindStep;
    if (fn == null) return false;
    return fn() == 0;
  }

  /// Habilita ou desabilita a captura de snapshots de rewind em tempo real.
  bool setRewindEnabled(bool enabled) {
    _ensureLoaded();
    final fn = _setRewindEnabled;
    if (fn == null) return false;
    return fn(enabled ? 1 : 0) == 0;
  }

  /// Lê as opções dinâmicas do core Libretro ativo em formato JSON.
  /// Retorna `null` quando a bridge/símbolo não estiver disponível ou sem opções.
  String? getCoreOptionsJson() {
    _ensureLoaded();
    final fn = _getCoreOptionsJson;
    if (fn == null) return null;
    final outBuf = calloc<Uint8>(_kCoreOptionsBufCap);
    try {
      final len = fn(outBuf, _kCoreOptionsBufCap);
      if (len <= 0) return null;
      final raw =
          utf8.decode(outBuf.asTypedList(len), allowMalformed: true).trim();
      return raw.isEmpty ? null : raw;
    } catch (_) {
      return null;
    } finally {
      calloc.free(outBuf);
    }
  }

  /// Atualiza uma opção dinâmica do core Libretro ativo (`key`, `value`).
  bool setCoreOption(String key, String value) {
    _ensureLoaded();
    final fn = _setCoreOption;
    if (fn == null) return false;
    final keyPtr = key.toNativeUtf8();
    final valPtr = value.toNativeUtf8();
    try {
      return fn(keyPtr, valPtr) == 0;
    } catch (_) {
      return false;
    } finally {
      calloc.free(keyPtr);
      calloc.free(valPtr);
    }
  }

  /// Limpa todos os cheats registrados no core Libretro ativo.
  /// Retorna `0` em sucesso, `-4` se bloqueado pelo RetroAchievements Hardcore, ou `< 0` em erro/indisponibilidade.
  int cheatReset() {
    _ensureLoaded();
    final fn = _cheatReset;
    if (fn == null) return -1;
    try {
      return fn();
    } catch (_) {
      return -1;
    }
  }

  /// Registra/alterna um cheat no core Libretro ativo.
  /// Retorna `0` em sucesso, `-4` se bloqueado pelo RetroAchievements Hardcore, ou `< 0` em erro/indisponibilidade.
  int cheatSet(int index, bool enabled, String code) {
    _ensureLoaded();
    final fn = _cheatSet;
    if (fn == null) return -1;
    final codePtr = code.toNativeUtf8();
    try {
      return fn(index, enabled ? 1 : 0, codePtr);
    } catch (_) {
      return -1;
    } finally {
      calloc.free(codePtr);
    }
  }

  /// Lê os logs recentes do ring buffer nativo da engine.
  /// Retorna string vazia quando indisponível.
  String getRecentLogs() {
    _ensureLoaded();
    final fn = _getRecentLogs;
    if (fn == null) return '';
    final outBuf = calloc<Uint8>(_kRecentLogsBufCap);
    try {
      final len = fn(outBuf, _kRecentLogsBufCap);
      if (len <= 0) return '';
      return utf8.decode(outBuf.asTypedList(len), allowMalformed: true);
    } catch (_) {
      return '';
    } finally {
      calloc.free(outBuf);
    }
  }

  /// Registra uma mensagem de log no ring buffer nativo (`level`: 0=DEBUG, 1=INFO, 2=WARN, 3=ERROR).
  void logNativeMessage(int level, String message) {
    _ensureLoaded();
    final fn = _logMessage;
    if (fn == null) return;
    final msgPtr = message.toNativeUtf8();
    try {
      fn(level, msgPtr);
    } catch (_) {
      // Ignora falhas de log para não afetar o fluxo principal.
    } finally {
      calloc.free(msgPtr);
    }
  }

  void swapDisc(int discIndex) {
    _ensureLoaded();
    _swapDisc?.call(discIndex);
  }

  /// Alterna em tempo real o modo Docked/Handheld e o perfil de controle do Switch:
  /// 0=Handheld, 1=ProController, 2=DualJoyCon, 3=JoyConRight, 4=JoyConLeft.
  void setSwitchMode({required bool docked, required int controllerProfile}) {
    _ensureLoaded();
    _setSwitchMode?.call(docked ? 1 : 0, controllerProfile.clamp(0, 4));
  }

  /// Simula gesto de agitar controle (Shake via acelerômetro/giroscópio) e/ou toque na tela.
  void triggerShakeOrTouch({bool shake = true, bool touch = true}) {
    _ensureLoaded();
    _triggerShakeOrTouch?.call(shake ? 1 : 0, touch ? 1 : 0);
  }

  /// Atualiza o estado contínuo da Stylus / Touchscreen (`x, y` em `-32767..=32767`).
  void setPointer({required bool pressed, required int x, required int y}) {
    _ensureLoaded();
    _setPointer?.call(
      pressed ? 1 : 0,
      x.clamp(-32767, 32767),
      y.clamp(-32767, 32767),
    );
  }

  /// Alterna entre Compatibilidade (Software) e Desempenho (Hardware/OpenGL) no N64 e PSP.
  void setHwAccel(bool enabled) {
    _ensureLoaded();
    _setHwAccel?.call(enabled ? 1 : 0);
  }

  /// Lista somente os controles físicos realmente conectados, com porta única e nome real.
  List<({int port, String name})> listInputDevices() {
    _ensureLoaded();
    final fn = _listInputDevices;
    if (fn == null) return const [];
    final buf = calloc<Uint8>(_kInputDevicesBufCap);
    try {
      final count = fn(buf, _kInputDevicesBufCap);
      if (count <= 0) return const [];
      final raw = buf.cast<Utf8>().toDartString();
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(
            (m) => (
              port: (m['port'] as num?)?.toInt() ?? 0,
              name: (m['name'] as String?) ?? 'Controller',
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    } finally {
      calloc.free(buf);
    }
  }

  /// Lê os botões SOMENTE da porta especificada (sem interferência de outros controles).
  int pollPortGamepad(int port) {
    _ensureLoaded();
    final fn = _pollPortGamepad;
    if (fn == null) return 0;
    return fn(port);
  }

  /// Lê os analógicos SOMENTE da porta especificada.
  (double lx, double ly, double rx, double ry) pollPortSticks(int port) {
    _ensureLoaded();
    final fn = _pollPortSticks;
    final buf = _stickBuf;
    if (fn == null || buf == null) return (0.0, 0.0, 0.0, 0.0);
    if (fn(port, buf) == 0) return (0.0, 0.0, 0.0, 0.0);
    return (buf[0], buf[1], buf[2], buf[3]);
  }

  bool canSaveState() {
    _ensureLoaded();
    return (_canSaveState?.call() ?? 0) == 1;
  }

  int currentSessionId() {
    _ensureLoaded();
    return _currentSessionId?.call() ?? 0;
  }

  void saveState(String path) {
    _ensureLoaded();
    final fn = _saveState;
    if (fn == null) return;
    final ptr = path.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  void loadState(String path) {
    _ensureLoaded();
    final fn = _loadState;
    if (fn == null) return;
    final ptr = path.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  Future<SaveStateResult> saveStateConfirmed(
    String path, {
    int expectedSessionId = 0,
    int timeoutMs = 5000,
  }) {
    _ensureLoaded();
    if (_lib == null) {
      return Future.value(
        const SaveStateResult(
          status: SaveStateStatus.sessionClosed,
          sessionId: 0,
          opId: 0,
          message: 'Bridge nativa indisponível.',
        ),
      );
    }
    return Isolate.run(
      () => _stateExCall(
        'emu_save_state_ex',
        path,
        expectedSessionId,
        timeoutMs,
      ),
    );
  }

  Future<SaveStateResult> loadStateConfirmed(
    String path, {
    int expectedSessionId = 0,
    int timeoutMs = 5000,
  }) {
    _ensureLoaded();
    if (_lib == null) {
      return Future.value(
        const SaveStateResult(
          status: SaveStateStatus.sessionClosed,
          sessionId: 0,
          opId: 0,
          message: 'Bridge nativa indisponível.',
        ),
      );
    }
    return Isolate.run(
      () => _stateExCall(
        'emu_load_state_ex',
        path,
        expectedSessionId,
        timeoutMs,
      ),
    );
  }

  static SaveStateResult _stateExCall(
    String symbol,
    String path,
    int expectedSessionId,
    int timeoutMs,
  ) {
    final lib = _openLibrary();
    if (lib == null) {
      return const SaveStateResult(
        status: SaveStateStatus.sessionClosed,
        sessionId: 0,
        opId: 0,
        message: 'Bridge nativa indisponível.',
      );
    }
    final fn = lib.lookupFunction<_EmuStateExNative, _EmuStateExDart>(symbol);
    final sessFn = lib.lookupFunction<_EmuU64VoidNative, _EmuU64VoidDart>(
        'emu_current_session_id');
    final pathPtr = path.toNativeUtf8();
    final opIdPtr = calloc<Uint64>(1);
    final msgPtr = calloc<Uint8>(_kStateExMsgCap);
    try {
      final code = fn(
        pathPtr,
        expectedSessionId,
        timeoutMs,
        opIdPtr,
        msgPtr,
        _kStateExMsgCap,
      );
      final bytes = msgPtr.asTypedList(_kStateExMsgCap);
      final zeroIdx = bytes.indexOf(0);
      final msgLen = zeroIdx < 0 ? _kStateExMsgCap : zeroIdx;
      final msg = utf8.decode(bytes.sublist(0, msgLen), allowMalformed: true);
      return SaveStateResult(
        status: SaveStateStatus.fromCode(code),
        sessionId: sessFn(),
        opId: opIdPtr.value,
        message: msg,
      );
    } catch (e) {
      return SaveStateResult(
        status: SaveStateStatus.coreFailed,
        sessionId: 0,
        opId: 0,
        message: e.toString(),
      );
    } finally {
      calloc.free(pathPtr);
      calloc.free(opIdPtr);
      calloc.free(msgPtr);
    }
  }

  bool _ensureFrameBufferCapacity(int requiredBytes) {
    if (requiredBytes <= _frameBufCap) return true;
    if (requiredBytes > _kMaxFrameBufCap) return false;
    final oldBuf = _frameBuf;
    _frameBuf = calloc<Uint8>(requiredBytes);
    _frameBufCap = requiredBytes;
    if (oldBuf != null) {
      calloc.free(oldBuf);
    }
    return true;
  }

  FrameData? pollFrame() {
    _ensureLoaded();
    final fn = _copyFrame;
    final outW = _outW;
    final outH = _outH;
    var buf = _frameBuf;
    if (fn == null || buf == null || outW == null || outH == null) return null;

    outW.value = 0;
    outH.value = 0;
    var newId = fn(_lastFrameId, buf, _frameBufCap, outW, outH);
    if (newId == 0) {
      final requiredBytes = outW.value * outH.value * 4;
      if (requiredBytes > _frameBufCap &&
          _ensureFrameBufferCapacity(requiredBytes)) {
        buf = _frameBuf!;
        outW.value = 0;
        outH.value = 0;
        newId = fn(_lastFrameId, buf, _frameBufCap, outW, outH);
      }
      if (newId == 0) return null;
    }

    final w = outW.value;
    final h = outH.value;
    final byteLen = w * h * 4;
    if (w == 0 || h == 0 || byteLen > _frameBufCap) return null;

    _lastFrameId = newId;
    final copy = Uint8List(byteLen)
      ..setRange(0, byteLen, buf.asTypedList(byteLen));
    return FrameData(rgba: copy, width: w, height: h, frameId: newId);
  }
}
