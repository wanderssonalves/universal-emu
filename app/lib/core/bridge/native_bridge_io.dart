import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart'
    show EventChannel, MethodChannel, PlatformException;

import '../rom/rom_archive.dart';

part 'native_bridge_cores.dart';
part 'native_bridge_emulation.dart';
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
  _EmuSetU32IntDart? _setAutoFrameskip;
  _EmuSetU32IntDart? _setAudioBufferMs;
  _EmuGetPerfCountersDart? _getPerfCounters;
  Pointer<Uint64>? _perfUnderrunsBuf;
  Pointer<Uint64>? _perfReadbackSkipsBuf;
  Pointer<Uint64>? _perfFrameUsBuf;
  Pointer<Uint32>? _perfTargetFpsMilliBuf;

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
      if (lib.providesSymbol('emu_set_auto_frameskip')) {
        _setAutoFrameskip =
            lib.lookupFunction<_EmuSetU32IntNative, _EmuSetU32IntDart>(
          'emu_set_auto_frameskip',
        );
      }
    } catch (_) {
      _setAutoFrameskip = null;
    }

    try {
      if (lib.providesSymbol('emu_set_audio_buffer_ms')) {
        _setAudioBufferMs =
            lib.lookupFunction<_EmuSetU32IntNative, _EmuSetU32IntDart>(
          'emu_set_audio_buffer_ms',
        );
      }
    } catch (_) {
      _setAudioBufferMs = null;
    }

    try {
      if (lib.providesSymbol('emu_get_perf_counters')) {
        _getPerfCounters = lib.lookupFunction<_EmuGetPerfCountersNative,
            _EmuGetPerfCountersDart>('emu_get_perf_counters');
        _perfUnderrunsBuf ??= calloc<Uint64>();
        _perfReadbackSkipsBuf ??= calloc<Uint64>();
        _perfFrameUsBuf ??= calloc<Uint64>();
        _perfTargetFpsMilliBuf ??= calloc<Uint32>();
      }
    } catch (_) {
      _getPerfCounters = null;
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
}
