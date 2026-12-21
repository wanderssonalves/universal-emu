import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart'
    show EventChannel, MethodChannel, PlatformException;

import '../../features/library/rom_archive.dart';

typedef _EmuSetSwitchModeNative = Void Function(Int32, Uint32);
typedef _EmuSetSwitchModeDart = void Function(int, int);
typedef _EmuTriggerShakeNative = Void Function(Int32, Int32);
typedef _EmuTriggerShakeDart = void Function(int, int);
typedef _EmuSetHwAccelNative = Void Function(Int32);
typedef _EmuSetHwAccelDart = void Function(int);
typedef _EmuListInputDevicesNative = Int32 Function(Pointer<Uint8>, Size);
typedef _EmuListInputDevicesDart = int Function(Pointer<Uint8>, int);
typedef _EmuPollPortGamepadNative = Uint32 Function(Uint32);
typedef _EmuPollPortGamepadDart = int Function(int);
typedef _EmuPollPortSticksNative = Int32 Function(Uint32, Pointer<Float>);
typedef _EmuPollPortSticksDart = int Function(int, Pointer<Float>);
typedef _EmuPollStandaloneSessionNative = Int32 Function(Pointer<Uint32>);
typedef _EmuPollStandaloneSessionDart = int Function(Pointer<Uint32>);
typedef _EmuGetPlayerAssignmentsNative = Int32 Function(Pointer<Uint8>, Size);
typedef _EmuGetPlayerAssignmentsDart = int Function(Pointer<Uint8>, int);
typedef _EmuSetPlayerAssignmentNative = Int32 Function(Uint32, Pointer<Utf8>);
typedef _EmuSetPlayerAssignmentDart = int Function(int, Pointer<Utf8>);
typedef _EmuSetCoreResolutionNative = Int32 Function(Pointer<Utf8>, Uint32);
typedef _EmuSetCoreResolutionDart = int Function(Pointer<Utf8>, int);

class FrameData {
  final Uint8List rgba;
  final int width;
  final int height;
  final int frameId;

  const FrameData({
    required this.rgba,
    required this.width,
    required this.height,
    required this.frameId,
  });
}

enum SaveStateStatus {
  ok,
  pending,
  unsupported,
  diskError,
  incompatibleState,
  sessionClosed,
  coreFailed,
  timeout;

  static SaveStateStatus fromCode(int code) {
    switch (code) {
      case 0:
        return SaveStateStatus.ok;
      case 1:
        return SaveStateStatus.pending;
      case 2:
        return SaveStateStatus.unsupported;
      case 3:
        return SaveStateStatus.diskError;
      case 4:
        return SaveStateStatus.incompatibleState;
      case 5:
        return SaveStateStatus.sessionClosed;
      case 6:
        return SaveStateStatus.coreFailed;
      case 7:
        return SaveStateStatus.timeout;
      default:
        return SaveStateStatus.coreFailed;
    }
  }
}

class SaveStateResult {
  final SaveStateStatus status;
  final int sessionId;
  final int opId;
  final String message;

  const SaveStateResult({
    required this.status,
    required this.sessionId,
    required this.opId,
    required this.message,
  });

  bool get isOk => status == SaveStateStatus.ok;
}

typedef _EmuStartNative = Int32 Function(
  Pointer<Utf8> corePath,
  Pointer<Utf8> romPath,
  Pointer<Utf8> systemDir,
  Pointer<Utf8> saveDir,
);
typedef _EmuStartDart = int Function(
  Pointer<Utf8> corePath,
  Pointer<Utf8> romPath,
  Pointer<Utf8> systemDir,
  Pointer<Utf8> saveDir,
);
typedef _EmuStartWithErrorNative = Int32 Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Uint8>,
  Size,
);
typedef _EmuStartWithErrorDart = int Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Uint8>,
  int,
);

typedef _EmuVoidNative = Void Function();
typedef _EmuVoidDart = void Function();

typedef _EmuSendInputNative = Void Function(Uint32 port, Uint16 bitmask);
typedef _EmuSendInputDart = void Function(int port, int bitmask);

typedef _EmuSetFloatNative = Void Function(Float value);
typedef _EmuSetFloatDart = void Function(double value);

typedef _EmuSwapDiscNative = Void Function(Uint32 discIndex);
typedef _EmuSwapDiscDart = void Function(int discIndex);

typedef _EmuPathVoidNative = Void Function(Pointer<Utf8> path);
typedef _EmuPathVoidDart = void Function(Pointer<Utf8> path);

typedef _EmuIntVoidNative = Int32 Function();
typedef _EmuIntVoidDart = int Function();

typedef _EmuU64VoidNative = Uint64 Function();
typedef _EmuU64VoidDart = int Function();

typedef _EmuStateExNative = Int32 Function(
  Pointer<Utf8> path,
  Uint64 expectedSessionId,
  Uint32 timeoutMs,
  Pointer<Uint64> outOpId,
  Pointer<Uint8> outMsg,
  Size outMsgCap,
);
typedef _EmuStateExDart = int Function(
  Pointer<Utf8> path,
  int expectedSessionId,
  int timeoutMs,
  Pointer<Uint64> outOpId,
  Pointer<Uint8> outMsg,
  int outMsgCap,
);

typedef _EmuCopyFrameNative = Uint64 Function(
  Uint64 lastFrameId,
  Pointer<Uint8> outBuf,
  Size outCap,
  Pointer<Uint32> outWidth,
  Pointer<Uint32> outHeight,
);
typedef _EmuCopyFrameDart = int Function(
  int lastFrameId,
  Pointer<Uint8> outBuf,
  int outCap,
  Pointer<Uint32> outWidth,
  Pointer<Uint32> outHeight,
);

typedef _EmuTwoStrIntNative = Int32 Function(Pointer<Utf8> a, Pointer<Utf8> b);
typedef _EmuTwoStrIntDart = int Function(Pointer<Utf8> a, Pointer<Utf8> b);

typedef _EmuPollGamepadNative = Uint32 Function();
typedef _EmuPollGamepadDart = int Function();

typedef _EmuInstallCoreNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> catalogJson,
  Pointer<Utf8> coreId,
);
typedef _EmuInstallCoreDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> catalogJson,
  Pointer<Utf8> coreId,
);

typedef _EmuFetchCoverNative = Size Function(
  Pointer<Utf8> cacheRoot,
  Pointer<Utf8> system,
  Pointer<Utf8> title,
  Pointer<Utf8> crc32,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuFetchCoverDart = int Function(
  Pointer<Utf8> cacheRoot,
  Pointer<Utf8> system,
  Pointer<Utf8> title,
  Pointer<Utf8> crc32,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuPollUiSticksNative = Int32 Function(
  Pointer<Float> lx,
  Pointer<Float> ly,
  Pointer<Float> rx,
  Pointer<Float> ry,
);
typedef _EmuPollUiSticksDart = int Function(
  Pointer<Float> lx,
  Pointer<Float> ly,
  Pointer<Float> rx,
  Pointer<Float> ry,
);

typedef _EmuRaLoginNative = Int32 Function(
  Pointer<Utf8> a,
  Pointer<Utf8> b,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuRaLoginDart = int Function(
  Pointer<Utf8> a,
  Pointer<Utf8> b,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuRaReadNative = Int32 Function(Pointer<Uint8> outBuf, Size outCap);
typedef _EmuRaReadDart = int Function(Pointer<Uint8> outBuf, int outCap);

typedef _EmuSetIntNative = Void Function(Int32 val);
typedef _EmuSetIntDart = void Function(int val);

typedef _EmuSwitchFwGetNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuSwitchFwGetDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Uint8> outBuf,
  int outCap,
);

typedef _EmuSwitchFwInstallNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Utf8> srcPath,
  Pointer<Uint8> outBuf,
  Size outCap,
);
typedef _EmuSwitchFwInstallDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> sysDir,
  Pointer<Utf8> srcPath,
  Pointer<Uint8> outBuf,
  int outCap,
);

/// Ponte FFI nativa (`dart:ffi`) para carregar `bridge.dll` (Windows) ou `libbridge.so` (Android).
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  int _frameBufCap = 1024 * 1024 * 4;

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
  _EmuSetFloatDart? _setVolume;
  _EmuSetFloatDart? _setFastForward;
  _EmuSwapDiscDart? _swapDisc;
  _EmuSetSwitchModeDart? _setSwitchMode;
  _EmuTriggerShakeDart? _triggerShakeOrTouch;
  _EmuSetHwAccelDart? _setHwAccel;
  _EmuListInputDevicesDart? _listInputDevices;
  _EmuPollPortGamepadDart? _pollPortGamepad;
  _EmuPollPortSticksDart? _pollPortSticks;
  _EmuPollStandaloneSessionDart? _pollStandaloneSession;
  _EmuGetPlayerAssignmentsDart? _getPlayerAssignments;
  _EmuSetPlayerAssignmentDart? _setPlayerAssignment;
  _EmuSetCoreResolutionDart? _setCoreResolution;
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

  static const MethodChannel _androidChannel =
      MethodChannel('universal_emu/android');
  static const EventChannel _androidImportProgressChannel =
      EventChannel('universal_emu/android_import_progress');
  Stream<Map<String, dynamic>>? _androidImportProgressStream;

  String? _androidDataDir;
  String? _androidNativeLibDir;

  /// Stream de progresso da importação SAF no Android
  /// (`current`, `total`, `fileName`, `percent`, `done`, `cancelled`, `error`).
  /// Retorna stream vazia em plataformas não-Android.
  Stream<Map<String, dynamic>> get androidImportProgressStream {
    if (!Platform.isAndroid) {
      return const Stream<Map<String, dynamic>>.empty();
    }
    return _androidImportProgressStream ??= _androidImportProgressChannel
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

  /// Solicita o cancelamento da importação SAF em andamento no Android.
  Future<void> cancelAndroidImport() async {
    if (!Platform.isAndroid) return;
    try {
      await _androidChannel.invokeMethod<void>('cancelImport');
    } catch (_) {}
  }

  /// Inicializa os diretórios nativos no Android via MethodChannel (`filesDir` e `nativeLibraryDir`).
  Future<void> initPlatformStorage() async {
    if (!Platform.isAndroid || _androidDataDir != null) return;
    try {
      final dir = await _androidChannel.invokeMethod<String>('getAppFilesDir');
      if (dir != null && dir.isNotEmpty) {
        _androidDataDir = dir;
      }
      final nativeDir =
          await _androidChannel.invokeMethod<String>('getNativeLibDir');
      if (nativeDir != null && nativeDir.isNotEmpty) {
        _androidNativeLibDir = nativeDir;
      }
    } catch (_) {}
  }

  String get dataRootDir {
    final base = Platform.isAndroid
        ? (_androidDataDir ?? Directory.systemTemp.path)
        : (Platform.environment['LOCALAPPDATA'] ??
            Platform.environment['USERPROFILE'] ??
            Directory.current.path);
    final dir = Directory('$base${Platform.pathSeparator}UniversalEmu');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir.path;
  }

  String get coresDir => _ensureSubdir('cores');
  String get biosDir => _ensureSubdir('bios');
  String get savesDir => _ensureSubdir('saves');
  String get coversDir => _ensureSubdir('cache${Platform.pathSeparator}covers');

  String _ensureSubdir(String name) {
    final d = Directory('$dataRootDir${Platform.pathSeparator}$name');
    if (!d.existsSync()) {
      d.createSync(recursive: true);
    }
    return d.path;
  }

  String get bundledCoresDir {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    return '$exeDir${Platform.pathSeparator}cores';
  }

  static String _resolveBinaryStem(String coreId) {
    switch (coreId) {
      case 'ue_ps3':
        return 'rpcs3';
      case 'ue_vita':
        return 'vita3k';
      case 'ue_wiiu':
        return 'cemu';
      default:
        return coreId;
    }
  }

  String coreBinaryPath(String coreId) {
    final aliasStem = _resolveBinaryStem(coreId);
    if (Platform.isAndroid) {
      if (_androidNativeLibDir != null && _androidNativeLibDir!.isNotEmpty) {
        final primaryAndroid =
            '$_androidNativeLibDir/lib${coreId}_libretro_android.so';
        if (File(primaryAndroid).existsSync()) return primaryAndroid;
        final aliasAndroid =
            '$_androidNativeLibDir/lib${aliasStem}_libretro_android.so';
        if (File(aliasAndroid).existsSync()) return aliasAndroid;
      }
      final userPrimaryAndroid =
          '$coresDir/${coreId}_libretro_android.so';
      if (File(userPrimaryAndroid).existsSync()) return userPrimaryAndroid;
      final userAliasAndroid =
          '$coresDir/${aliasStem}_libretro_android.so';
      if (File(userAliasAndroid).existsSync()) return userAliasAndroid;
      final userLibPrimaryAndroid =
          '$coresDir/lib${coreId}_libretro_android.so';
      if (File(userLibPrimaryAndroid).existsSync()) {
        return userLibPrimaryAndroid;
      }
    }
    final ext = Platform.isWindows
        ? 'dll'
        : Platform.isMacOS
            ? 'dylib'
            : 'so';
    final primaryName = '${coreId}_libretro.$ext';
    final primaryBundled = '$bundledCoresDir${Platform.pathSeparator}$primaryName';
    if (File(primaryBundled).existsSync()) {
      return primaryBundled;
    }
    final aliasName = '${aliasStem}_libretro.$ext';
    final aliasBundled = '$bundledCoresDir${Platform.pathSeparator}$aliasName';
    if (File(aliasBundled).existsSync()) {
      return aliasBundled;
    }
    final primaryUser = '$coresDir${Platform.pathSeparator}$primaryName';
    if (File(primaryUser).existsSync()) {
      return primaryUser;
    }
    return '$coresDir${Platform.pathSeparator}$aliasName';
  }

  String biosFilePath(String fileName) =>
      '$biosDir${Platform.pathSeparator}$fileName';

  bool biosExists(String fileName) => File(biosFilePath(fileName)).existsSync();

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
    } else if (Platform.isAndroid || Platform.isLinux) {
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
      _pollUiGamepad = lib
          .lookupFunction<_EmuPollGamepadNative, _EmuPollGamepadDart>('emu_poll_ui_gamepad');
      _pollUiSticks = lib
          .lookupFunction<_EmuPollUiSticksNative, _EmuPollUiSticksDart>('emu_poll_ui_sticks');
    } catch (e) {
      stderr.writeln('[bridge] simbolos de controle indisponiveis: $e');
    }

    try {
      _pause = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_pause');
      _resume = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_resume');
      _reset = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_reset');
      _sendInput = lib.lookupFunction<_EmuSendInputNative, _EmuSendInputDart>('emu_send_input');
      _setVolume = lib.lookupFunction<_EmuSetFloatNative, _EmuSetFloatDart>('emu_set_volume');
      _setFastForward =
          lib.lookupFunction<_EmuSetFloatNative, _EmuSetFloatDart>('emu_set_fast_forward');
      _swapDisc = lib.lookupFunction<_EmuSwapDiscNative, _EmuSwapDiscDart>('emu_swap_disc');
      _saveState = lib.lookupFunction<_EmuPathVoidNative, _EmuPathVoidDart>('emu_save_state');
      _loadState = lib.lookupFunction<_EmuPathVoidNative, _EmuPathVoidDart>('emu_load_state');
      _copyFrame = lib.lookupFunction<_EmuCopyFrameNative, _EmuCopyFrameDart>('emu_copy_frame');
      _isCoreInstalled = lib
          .lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>('emu_is_core_installed');
      _removeCore =
          lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>('emu_remove_core');
      _validateBios =
          lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>('emu_validate_bios');
      _launchStandalone = lib
          .lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>('emu_launch_standalone');

      _frameBuf = calloc<Uint8>(_frameBufCap);
      _outW = calloc<Uint32>(1);
      _outH = calloc<Uint32>(1);
      _stickBuf = calloc<Float>(4);
    } catch (e) {
      stderr.writeln('[bridge] falha ao carregar simbolos essenciais: $e');
      _lib = null;
      return;
    }

    // Simbolos opcionais: a ausencia de cada um nao derruba o restante.
    try {
      _canSaveState =
          lib.lookupFunction<_EmuIntVoidNative, _EmuIntVoidDart>('emu_can_save_state');
      _currentSessionId =
          lib.lookupFunction<_EmuU64VoidNative, _EmuU64VoidDart>('emu_current_session_id');
    } catch (_) {
      _canSaveState = null;
      _currentSessionId = null;
    }

    try {
      _setSwitchMode = lib.lookupFunction<_EmuSetSwitchModeNative, _EmuSetSwitchModeDart>(
          'emu_set_switch_mode');
      _triggerShakeOrTouch = lib.lookupFunction<_EmuTriggerShakeNative, _EmuTriggerShakeDart>(
          'emu_trigger_shake_or_touch');
      _setHwAccel = lib.lookupFunction<_EmuSetHwAccelNative, _EmuSetHwAccelDart>(
          'emu_set_hw_accel');
      _listInputDevices = lib.lookupFunction<_EmuListInputDevicesNative, _EmuListInputDevicesDart>(
          'emu_list_input_devices');
      _pollPortGamepad = lib.lookupFunction<_EmuPollPortGamepadNative, _EmuPollPortGamepadDart>(
          'emu_poll_port_gamepad');
      _pollPortSticks = lib.lookupFunction<_EmuPollPortSticksNative, _EmuPollPortSticksDart>(
          'emu_poll_port_sticks');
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
      _getPlayerAssignments = lib.lookupFunction<
          _EmuGetPlayerAssignmentsNative,
          _EmuGetPlayerAssignmentsDart>('emu_get_player_assignments');
      _setPlayerAssignment = lib.lookupFunction<
          _EmuSetPlayerAssignmentNative,
          _EmuSetPlayerAssignmentDart>('emu_set_player_assignment');
    } catch (_) {
      _getPlayerAssignments = null;
      _setPlayerAssignment = null;
    }

    try {
      _setCoreResolution = lib.lookupFunction<
          _EmuSetCoreResolutionNative,
          _EmuSetCoreResolutionDart>('emu_set_core_resolution');
    } catch (_) {
      _setCoreResolution = null;
    }

    try {
      _raSetNextSystem =
          lib.lookupFunction<_EmuPathVoidNative, _EmuPathVoidDart>('emu_ra_set_next_system');
      _raLogout = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_ra_logout');
      _raSetHardcore =
          lib.lookupFunction<_EmuSetIntNative, _EmuSetIntDart>('emu_ra_set_hardcore');
      _raUserInfo =
          lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>('emu_ra_user_info');
      _raGameSummary =
          lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>('emu_ra_game_summary');
      _raPollEvents =
          lib.lookupFunction<_EmuRaReadNative, _EmuRaReadDart>('emu_ra_poll_events');
    } catch (e) {
      stderr.writeln('[bridge] simbolos de RetroAchievements indisponiveis: $e');
    }
  }

  bool isCoreInstalled(String coreId) {
    final sep = Platform.pathSeparator;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final userProfile = Platform.environment['USERPROFILE'] ?? '';
    if (coreId == 'ue_switch') {
      return File('$exeDir${sep}emulators${sep}ryujinx${sep}Ryujinx.exe').existsSync() ||
          File('$exeDir${sep}emulators${sep}eden${sep}eden.exe').existsSync() ||
          (userProfile.isNotEmpty &&
              File('$userProfile${sep}Downloads${sep}Pokemon_Emulacao${sep}01_Emuladores${sep}04_Switch_Ryujinx${sep}Ryujinx.exe')
                  .existsSync());
    }
    if (coreId == 'ue_ps3') {
      return File('$exeDir${sep}emulators${sep}rpcs3${sep}rpcs3.exe').existsSync() ||
          (userProfile.isNotEmpty &&
              File('$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}RPCS3${sep}rpcs3.exe')
                  .existsSync());
    }
    if (coreId == 'ue_wiiu') {
      return File('$exeDir${sep}emulators${sep}cemu${sep}Cemu.exe').existsSync() ||
          (userProfile.isNotEmpty &&
              File('$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}Cemu${sep}Cemu_2.6${sep}Cemu.exe')
                  .existsSync());
    }
    if (coreId == 'ue_vita') {
      return File('$exeDir${sep}emulators${sep}vita3k${sep}Vita3K.exe').existsSync() ||
          (userProfile.isNotEmpty &&
              File('$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}Vita3K${sep}Vita3K.exe')
                  .existsSync());
    }
    if (File(coreBinaryPath(coreId)).existsSync()) {
      return true;
    }
    _ensureLoaded();
    final fn = _isCoreInstalled;
    if (fn == null) return false;
    final dirPtr = coresDir.toNativeUtf8();
    final idPtr = coreId.toNativeUtf8();
    try {
      return fn(dirPtr, idPtr) == 1;
    } finally {
      calloc.free(dirPtr);
      calloc.free(idPtr);
    }
  }

  Future<bool> installCore(String catalogJson, String coreId) async {
    if (isCoreInstalled(coreId)) return true;
    final targetCoresDir = coresDir;
    _ensureLoaded();
    if (_lib != null) {
      final ok = await Isolate.run(() {
        try {
          final lib = _openLibrary();
          if (lib == null) return false;
          final fn = lib.lookupFunction<_EmuInstallCoreNative, _EmuInstallCoreDart>(
              'emu_install_core');
          final dirPtr = targetCoresDir.toNativeUtf8();
          final catPtr = catalogJson.toNativeUtf8();
          final idPtr = coreId.toNativeUtf8();
          try {
            return fn(dirPtr, catPtr, idPtr) == 0;
          } finally {
            calloc.free(dirPtr);
            calloc.free(catPtr);
            calloc.free(idPtr);
          }
        } catch (_) {
          return false;
        }
      });
      if (ok) return true;
    }
    return _installCoreViaDartHttp(catalogJson, coreId, targetCoresDir);
  }

  Future<bool> _installCoreViaDartHttp(
    String catalogJson,
    String coreId,
    String targetCoresDir,
  ) async {
    try {
      final decoded = jsonDecode(catalogJson) as Map<String, dynamic>;
      final cores = (decoded['cores'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();
      Map<String, dynamic>? entry;
      for (final c in cores) {
        if (c['id'] == coreId) {
          entry = c;
          break;
        }
      }
      if (entry == null) return false;
      final downloads = entry['downloads'] as Map<String, dynamic>? ?? const {};
      final key = Platform.isAndroid
          ? 'android-arm64'
          : Platform.isWindows
              ? 'windows-x86_64'
              : 'linux-x86_64';
      final url = downloads[key] as String?;
      if (url == null || url.isEmpty) return false;

      final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
      try {
        final req = await client.getUrl(Uri.parse(url));
        req.headers.set(HttpHeaders.userAgentHeader, 'UniversalEmu/1.0');
        final resp = await req.close();
        if (resp.statusCode != 200) return false;
        final builder = BytesBuilder(copy: false);
        await for (final chunk in resp) {
          builder.add(chunk);
        }
        final bytes = builder.takeBytes();
        final dir = Directory(targetCoresDir);
        if (!dir.existsSync()) dir.createSync(recursive: true);

        final tmpZip = File('${dir.path}${Platform.pathSeparator}_tmp_$coreId.zip');
        await tmpZip.writeAsBytes(bytes, flush: true);
        final extractRoot = Directory('${dir.path}${Platform.pathSeparator}_extract_$coreId');
        try {
          final folder = await RomArchiveExtraction().extract(tmpZip.path, extractRoot);
          final ext = Platform.isWindows ? '.dll' : '.so';
          await for (final entity in folder.list(recursive: true, followLinks: false)) {
            if (entity is File && entity.path.toLowerCase().endsWith(ext)) {
              final base = entity.path.split('/').last.split('\\').last;
              final outFile = File('${dir.path}${Platform.pathSeparator}$base');
              await entity.copy(outFile.path);
              return outFile.existsSync() && outFile.lengthSync() > 0;
            }
          }
          return false;
        } finally {
          if (tmpZip.existsSync()) tmpZip.deleteSync();
          if (extractRoot.existsSync()) extractRoot.deleteSync(recursive: true);
        }
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return false;
    }
  }

  bool removeCore(String coreId) {
    _ensureLoaded();
    final fn = _removeCore;
    if (fn == null) return false;
    final dirPtr = coresDir.toNativeUtf8();
    final idPtr = coreId.toNativeUtf8();
    try {
      return fn(dirPtr, idPtr) == 0;
    } finally {
      calloc.free(dirPtr);
      calloc.free(idPtr);
    }
  }

  /// Baixa a capa oficial do jogo via `libretro-thumbnails` em Isolate separada.
  Future<String?> fetchCover(String system, String title, String cacheKey) async {
    _ensureLoaded();
    if (_lib == null) return null;
    final root = coversDir;

    return Isolate.run(() {
      try {
        final lib = _openLibrary();
        if (lib == null) return null;
        final fn = lib.lookupFunction<_EmuFetchCoverNative, _EmuFetchCoverDart>(
            'emu_fetch_cover');
        final rootPtr = root.toNativeUtf8();
        final sysPtr = system.toNativeUtf8();
        final titlePtr = title.toNativeUtf8();
        final keyPtr = cacheKey.toNativeUtf8();
        final outBuf = calloc<Uint8>(2048);
        try {
          final len = fn(rootPtr, sysPtr, titlePtr, keyPtr, outBuf, 2048);
          if (len <= 0) return null;
          return utf8.decode(outBuf.asTypedList(len));
        } finally {
          calloc.free(rootPtr);
          calloc.free(sysPtr);
          calloc.free(titlePtr);
          calloc.free(keyPtr);
          calloc.free(outBuf);
        }
      } catch (_) {
        return null;
      }
    });
  }

  int validateBios(String path, String expectedMd5) {
    _ensureLoaded();
    final fn = _validateBios;
    if (fn == null) return -1;
    final pPtr = path.toNativeUtf8();
    final mPtr = expectedMd5.toNativeUtf8();
    try {
      return fn(pPtr, mPtr);
    } finally {
      calloc.free(pPtr);
      calloc.free(mPtr);
    }
  }

  Future<int> importBiosFile(
    String sourcePath,
    String targetFileName,
    String expectedMd5,
  ) async {
    try {
      final dest = biosFilePath(targetFileName);
      await File(sourcePath).copy(dest);
      return validateBios(dest, expectedMd5);
    } catch (_) {
      return -1;
    }
  }

  bool launchStandalone(String exePath, String romPath) {
    _ensureLoaded();
    final fn = _launchStandalone;
    if (fn == null) return false;
    final exePtr = exePath.toNativeUtf8();
    final romPtr = romPath.toNativeUtf8();
    try {
      return fn(exePtr, romPtr) == 0;
    } finally {
      calloc.free(exePtr);
      calloc.free(romPtr);
    }
  }

  /// Consulta o estado da sessão standalone atual:
  /// status == 1 (em execução), status == 0 (encerrada com elapsedSeconds), status == -1 (sem sessão).
  ({int status, int elapsedSeconds}) pollStandaloneSession() {
    _ensureLoaded();
    final fn = _pollStandaloneSession;
    if (fn == null) return (status: -1, elapsedSeconds: 0);
    final outSecs = calloc<Uint32>(1);
    try {
      final status = fn(outSecs);
      return (status: status, elapsedSeconds: outSecs.value);
    } finally {
      calloc.free(outSecs);
    }
  }

  /// Lê as atribuições persistidas de controle por jogador (porta 0..3 -> nome do dispositivo).
  Map<int, String> getPlayerAssignments() {
    _ensureLoaded();
    final fn = _getPlayerAssignments;
    if (fn == null) return const {};
    const cap = 4096;
    final buf = calloc<Uint8>(cap);
    try {
      final len = fn(buf, cap);
      if (len <= 0) return const {};
      final raw = utf8.decode(buf.asTypedList(len), allowMalformed: true).trim();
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
            final name = (item['device_name'] ?? item['device'] ?? item['name']) as String?;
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

  /// Define a escala de resolução interna 3D (1=Nativo, 2=HD, 3=Full HD) para um core.
  void setCoreResolution(String coreId, int scale) {
    _ensureLoaded();
    final fn = _setCoreResolution;
    if (fn == null) return;
    final idPtr = coreId.toNativeUtf8();
    try {
      fn(idPtr, scale.clamp(1, 3));
    } finally {
      calloc.free(idPtr);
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
    final result = _sessionQueue.then((_) => Isolate.run(
      () => _startCore(corePath, romPath, system, saves),
    )).catchError((Object error) => (code: -1, message: 'Falha ao abrir a bridge: $error'));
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
    if (lib == null) return (code: -1, message: 'Bridge de emulação indisponível.');
    final corePtr = corePath.toNativeUtf8();
    final romPtr = romPath.toNativeUtf8();
    final sysPtr = system.toNativeUtf8();
    final savPtr = saves.toNativeUtf8();
    const messageCapacity = 4096;
    final messagePtr = calloc<Uint8>(messageCapacity);
    try {
      if (lib.providesSymbol('emu_start_with_error')) {
        final fn = lib.lookupFunction<_EmuStartWithErrorNative, _EmuStartWithErrorDart>(
          'emu_start_with_error',
        );
        final code = fn(corePtr, romPtr, sysPtr, savPtr, messagePtr, messageCapacity);
        final message = messagePtr.cast<Utf8>().toDartString();
        return (code: code, message: message.isEmpty ? null : message);
      }
      final fn = lib.lookupFunction<_EmuStartNative, _EmuStartDart>('emu_start');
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
    _sessionQueue = _sessionQueue.then((_) => Isolate.run(_stopCore))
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
    const cap = 4096;
    final buf = calloc<Uint8>(cap);
    try {
      final count = fn(buf, cap);
      if (count <= 0) return const [];
      final raw = buf.cast<Utf8>().toDartString();
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map((m) => (
                port: (m['port'] as num?)?.toInt() ?? 0,
                name: (m['name'] as String?) ?? 'Controller',
              ))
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
      return Future.value(const SaveStateResult(
        status: SaveStateStatus.sessionClosed,
        sessionId: 0,
        opId: 0,
        message: 'Bridge nativa indisponível.',
      ));
    }
    return Isolate.run(
      () => _stateExCall('emu_save_state_ex', path, expectedSessionId, timeoutMs),
    );
  }

  Future<SaveStateResult> loadStateConfirmed(
    String path, {
    int expectedSessionId = 0,
    int timeoutMs = 5000,
  }) {
    _ensureLoaded();
    if (_lib == null) {
      return Future.value(const SaveStateResult(
        status: SaveStateStatus.sessionClosed,
        sessionId: 0,
        opId: 0,
        message: 'Bridge nativa indisponível.',
      ));
    }
    return Isolate.run(
      () => _stateExCall('emu_load_state_ex', path, expectedSessionId, timeoutMs),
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
    final sessFn =
        lib.lookupFunction<_EmuU64VoidNative, _EmuU64VoidDart>('emu_current_session_id');
    final pathPtr = path.toNativeUtf8();
    final opIdPtr = calloc<Uint64>(1);
    const msgCap = 512;
    final msgPtr = calloc<Uint8>(msgCap);
    try {
      final code = fn(pathPtr, expectedSessionId, timeoutMs, opIdPtr, msgPtr, msgCap);
      final bytes = msgPtr.asTypedList(msgCap);
      final zeroIdx = bytes.indexOf(0);
      final msgLen = zeroIdx < 0 ? msgCap : zeroIdx;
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

  FrameData? pollFrame() {
    _ensureLoaded();
    final fn = _copyFrame;
    final buf = _frameBuf;
    final outW = _outW;
    final outH = _outH;
    if (fn == null || buf == null || outW == null || outH == null) return null;

    final newId = fn(_lastFrameId, buf, _frameBufCap, outW, outH);
    if (newId == 0) {
      final requiredBytes = outW.value * outH.value * 4;
      if (requiredBytes > _frameBufCap && requiredBytes <= 4096 * 4096 * 4) {
        _frameBuf = calloc<Uint8>(requiredBytes);
        _frameBufCap = requiredBytes;
        calloc.free(buf);
      }
      return null;
    }

    final w = outW.value;
    final h = outH.value;
    final byteLen = w * h * 4;
    if (w == 0 || h == 0 || byteLen > _frameBufCap) return null;

    _lastFrameId = newId;
    final copy = Uint8List.fromList(buf.asTypedList(byteLen));
    return FrameData(rgba: copy, width: w, height: h, frameId: newId);
  }

  Future<List<String>> pickRomFiles({Set<String>? allowedExtensions}) async {
    if (Platform.isAndroid) {
      try {
        final list =
            await _androidChannel.invokeListMethod<String>('pickRomFiles');
        return list ?? const <String>[];
      } on PlatformException catch (e) {
        if (e.code == 'INSUFFICIENT_STORAGE') rethrow;
        return const <String>[];
      } catch (_) {
        return const <String>[];
      }
    }
    if (!Platform.isWindows) return const <String>[];
    final extPatterns = (allowedExtensions != null && allowedExtensions.isNotEmpty)
        ? allowedExtensions
            .map((e) => e.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''))
            .where((e) => e.isNotEmpty)
            .map((e) => '*.$e')
            .toSet()
            .join(';')
        : '*.gba;*.gb;*.gbc;*.nes;*.sfc;*.smc;*.n64;*.z64;*.v64;*.nds;*.3ds;*.md;*.gen;*.sms;*.gg;*.chd;*.cue;*.iso;*.cso;*.pbp;*.a26;*.a78;*.ngp;*.ngc;*.nsp;*.xci;*.nca;*.nro;*.wua;*.wux;*.wud;*.rpx;*.pkg;*.sfo;*.sfb;*.self;*.elf;*.bin;*.vpk;*.zip;*.7z';
    final script = '''
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.Title = "Selecionar Jogos (ROMs) - Universal Emu"
\$dlg.Multiselect = \$true
\$dlg.Filter = "Todos os Jogos ($extPatterns)|$extPatterns|Todos os Arquivos (*.*)|*.*"
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  \$dlg.FileNames | ForEach-Object { Write-Output \$_ }
}
''';
    try {
      final result = await Process.run('powershell', ['-NoProfile', '-STA', '-Command', script]);
      if (result.exitCode != 0) return const <String>[];
      return result.stdout
          .toString()
          .split(RegExp(r'\r?\n'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return const <String>[];
    }
  }

  Future<List<String>> pickRomFolder({Set<String>? allowedExtensions}) async {
    if (Platform.isAndroid) {
      try {
        final list = await _androidChannel.invokeListMethod<String>(
          'pickRomFolder',
          <String, dynamic>{
            if (allowedExtensions != null && allowedExtensions.isNotEmpty)
              'extensions': allowedExtensions.toList(),
          },
        );
        return list ?? const <String>[];
      } on PlatformException catch (e) {
        if (e.code == 'INSUFFICIENT_STORAGE') rethrow;
        return const <String>[];
      } catch (_) {
        return const <String>[];
      }
    }
    final folder = await pickFolder();
    if (folder == null || folder.isEmpty) return const <String>[];
    final exts = (allowedExtensions != null && allowedExtensions.isNotEmpty)
        ? allowedExtensions
            .map((e) => e.trim().toLowerCase().replaceAll('.', ''))
            .where((e) => e.isNotEmpty)
            .toSet()
        : const <String>{
            'gba', 'gb', 'gbc', 'nes', 'fds', 'sfc', 'smc', 'n64', 'z64', 'v64',
            'nds', '3ds', 'cci', 'cia', 'md', 'gen', 'smd', 'sms', 'gg', 'chd',
            'cue', 'iso', 'cso', 'pbp', 'bin', 'a26', 'a78', 'ngp', 'ngc', 'pce',
            'nsp', 'xci', 'nca', 'nro', 'wua', 'wux', 'wud', 'rpx', 'pkg', 'sfo',
            'sfb', 'self', 'elf', 'vpk', 'zip', '7z',
          };
    return scanFolderForRoms(folder, exts);
  }

  Future<String?> pickFolder() async {
    if (!Platform.isWindows) return null;
    const script = r'''
Add-Type -AssemblyName System.Windows.Forms
$dlg = New-Object System.Windows.Forms.FolderBrowserDialog
$dlg.Description = "Selecionar pasta de jogos (ROMs) - Universal Emu"
if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  Write-Output $dlg.SelectedPath
}
''';
    try {
      final result = await Process.run('powershell', ['-NoProfile', '-STA', '-Command', script]);
      if (result.exitCode != 0) return null;
      final path = result.stdout.toString().trim();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> pickSingleFile({String title = 'Selecionar arquivo'}) async {
    if (!Platform.isWindows) return null;
    final safeTitle = title.replaceAll('"', '');
    final script = '''
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.Title = "$safeTitle"
\$dlg.Multiselect = \$false
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  Write-Output \$dlg.FileName
}
''';
    try {
      final result = await Process.run('powershell', ['-NoProfile', '-STA', '-Command', script]);
      if (result.exitCode != 0) return null;
      final path = result.stdout.toString().trim();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> scanFolderForRoms(
    String folderPath,
    Set<String> extensions,
  ) async {
    final dir = Directory(folderPath);
    if (!dir.existsSync()) return const <String>[];
    final found = <String>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final nameLower = entity.path.toLowerCase();
      if (nameLower.contains('bios') ||
          nameLower.contains('scph') ||
          nameLower.endsWith('.srm') ||
          nameLower.endsWith('.sav') ||
          nameLower.endsWith('.state')) {
        continue;
      }
      final dot = nameLower.lastIndexOf('.');
      if (dot < 0) continue;
      final ext = nameLower.substring(dot + 1);
      if (extensions.contains(ext)) {
        found.add(entity.path);
      }
    }
    return found;
  }

  Future<String?> loadLibraryJson() async {
    final file = File('$dataRootDir${Platform.pathSeparator}library.json');
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  Future<void> saveLibraryJson(String json) async {
    final file = File('$dataRootDir${Platform.pathSeparator}library.json');
    await file.writeAsString(json);
  }

  Future<String?> loadSettingsJson() async {
    final file = File('$dataRootDir${Platform.pathSeparator}settings.json');
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  Future<void> saveSettingsJson(String json) async {
    final file = File('$dataRootDir${Platform.pathSeparator}settings.json');
    await file.writeAsString(json);
  }

  Future<String?> loadProfileJson() async {
    final file = File('$dataRootDir${Platform.pathSeparator}profile.json');
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  Future<void> saveProfileJson(String json) async {
    final file = File('$dataRootDir${Platform.pathSeparator}profile.json');
    await file.writeAsString(json);
  }

  void setNextSystem(String system) {
    _ensureLoaded();
    final fn = _raSetNextSystem;
    if (fn == null) return;
    final ptr = system.toNativeUtf8();
    try {
      fn(ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  Future<({Map<String, dynamic>? user, String? error})> raLoginPassword(
    String username,
    String password,
  ) {
    return Isolate.run(() => _raTwoArgCall('emu_ra_login_password', username, password))
        .then((res) => (user: res.data, error: res.error));
  }

  Future<({Map<String, dynamic>? user, String? error})> raLoginToken(
    String username,
    String token,
  ) {
    return Isolate.run(() => _raTwoArgCall('emu_ra_login_token', username, token))
        .then((res) => (user: res.data, error: res.error));
  }

  Future<({Map<String, dynamic>? summary, String? error})> raPreviewGame(
    String system,
    String romPath,
  ) {
    return Isolate.run(() => _raTwoArgCall('emu_ra_preview_game', system, romPath))
        .then((res) => (summary: res.data, error: res.error));
  }

  static ({Map<String, dynamic>? data, String? error}) _raTwoArgCall(
    String symbol,
    String a,
    String b,
  ) {
    final lib = _openLibrary();
    if (lib == null) return (data: null, error: 'bridge.dll não encontrada');
    final fn = lib.lookupFunction<_EmuRaLoginNative, _EmuRaLoginDart>(symbol);
    const cap = 512 * 1024;
    final aPtr = a.toNativeUtf8();
    final bPtr = b.toNativeUtf8();
    final outBuf = calloc<Uint8>(cap);
    try {
      final len = fn(aPtr, bPtr, outBuf, cap);
      if (len > 0) {
        final raw = utf8.decode(outBuf.asTypedList(len));
        return (data: jsonDecode(raw) as Map<String, dynamic>, error: null);
      }
      if (len == -2) {
        final bytes = outBuf.asTypedList(1024);
        final zeroIdx = bytes.indexOf(0);
        final msg = utf8.decode(zeroIdx >= 0 ? bytes.sublist(0, zeroIdx) : bytes).trim();
        return (data: null, error: msg.isEmpty ? 'Falha na requisição' : msg);
      }
      return (data: null, error: 'Erro interno ($len)');
    } catch (e) {
      return (data: null, error: e.toString());
    } finally {
      calloc.free(aPtr);
      calloc.free(bPtr);
      calloc.free(outBuf);
    }
  }

  void raLogout() {
    _ensureLoaded();
    _raLogout?.call();
  }

  void raSetHardcore(bool enabled) {
    _ensureLoaded();
    _raSetHardcore?.call(enabled ? 1 : 0);
  }

  Map<String, dynamic>? _raReadJson(_EmuRaReadDart? fn, {int cap = 512 * 1024}) {
    if (fn == null) return null;
    final outBuf = calloc<Uint8>(cap);
    try {
      final len = fn(outBuf, cap);
      if (len <= 0) return null;
      final raw = utf8.decode(outBuf.asTypedList(len));
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    } finally {
      calloc.free(outBuf);
    }
  }

  Map<String, dynamic>? raUserInfo() {
    _ensureLoaded();
    return _raReadJson(_raUserInfo, cap: 32 * 1024);
  }

  Map<String, dynamic>? raGameSummary() {
    _ensureLoaded();
    return _raReadJson(_raGameSummary, cap: 512 * 1024);
  }

  List<Map<String, dynamic>> raPollEvents() {
    _ensureLoaded();
    final fn = _raPollEvents;
    if (fn == null) return const <Map<String, dynamic>>[];
    const cap = 64 * 1024;
    final outBuf = calloc<Uint8>(cap);
    try {
      final len = fn(outBuf, cap);
      if (len <= 0) return const <Map<String, dynamic>>[];
      final raw = utf8.decode(outBuf.asTypedList(len));
      final list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return const <Map<String, dynamic>>[];
    } finally {
      calloc.free(outBuf);
    }
  }

  Future<String?> scaffoldEmuDeckFolders() async {
    try {
      final romsRoot = Directory('$dataRootDir${Platform.pathSeparator}roms');
      if (!romsRoot.existsSync()) {
        romsRoot.createSync(recursive: true);
      }
      const systems = <String, String>{
        'nes': 'Nintendo Entertainment System (NES)\nExtensões: .nes, .fds\nBIOS: Não obrigatória',
        'snes': 'Super Nintendo (SNES)\nExtensões: .sfc, .smc\nBIOS: Não obrigatória',
        'gba': 'Game Boy Advance (GBA)\nExtensões: .gba\nBIOS: gba_bios.bin (opcional)',
        'gbc': 'Game Boy / Game Boy Color (GB/GBC)\nExtensões: .gb, .gbc\nBIOS: Não obrigatória',
        'n64': 'Nintendo 64 (N64)\nExtensões: .z64, .n64, .v64\nBIOS: Não obrigatória',
        'nds': 'Nintendo DS (NDS)\nExtensões: .nds, .dsi\nBIOS: Não obrigatória',
        '3ds': 'Nintendo 3DS\nExtensões: .3ds, .cia, .cci\nBIOS: Não obrigatória',
        'gc_wii': 'GameCube / Wii\nExtensões: .rvz, .gcm, .wbfs\nBIOS: Não obrigatória',
        'megadrive': 'Mega Drive / Master System\nExtensões: .md, .gen, .sms, .gg\nBIOS: Não obrigatória',
        'saturn': 'Sega Saturn\nExtensões: .ccd, .chd, .cue\nBIOS: Obrigatória',
        'dreamcast': 'Sega Dreamcast\nExtensões: .cdi, .gdi, .chd\nBIOS: Não obrigatória',
        'ps1': 'PlayStation 1 (PS1)\nExtensões: .chd, .cue, .bin, .m3u\nBIOS: scph5501.bin / scph5500.bin / scph5502.bin',
        'ps2': 'PlayStation 2 (PS2)\nExtensões: .iso, .chd, .gz\nBIOS: Obrigatória',
        'psp': 'PlayStation Portable (PSP)\nExtensões: .iso, .cso, .pbp\nBIOS: Não obrigatória',
      };
      for (final entry in systems.entries) {
        final sysDir = Directory('${romsRoot.path}${Platform.pathSeparator}${entry.key}');
        if (!sysDir.existsSync()) {
          sysDir.createSync(recursive: true);
        }
        final infoFile = File('${sysDir.path}${Platform.pathSeparator}systeminfo.txt');
        if (!infoFile.existsSync()) {
          await infoFile.writeAsString(
            'Universal_Emu — ${entry.value}\nColoque suas ROMs nesta pasta.\n',
          );
        }
      }
      return romsRoot.path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> backupSavesZip() async {
    if (!Platform.isWindows) return null;
    try {
      final src = savesDir;
      final srcDir = Directory(src);
      if (!srcDir.existsSync()) return null;
      final profile = Platform.environment['USERPROFILE'] ?? dataRootDir;
      final downloads = Directory('$profile${Platform.pathSeparator}Downloads');
      if (!downloads.existsSync()) {
        downloads.createSync(recursive: true);
      }
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final ts =
          '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
      final zipPath =
          '${downloads.path}${Platform.pathSeparator}UniversalEmu_Saves_Backup_$ts.zip';
      final escapedSrc = src.replaceAll("'", "''");
      final escapedDest = zipPath.replaceAll("'", "''");
      final cmd =
          "Compress-Archive -Path '$escapedSrc\\*' -DestinationPath '$escapedDest' -Force";
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-Command', cmd],
      );
      if (result.exitCode == 0 && File(zipPath).existsSync()) {
        return zipPath;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> openFolderInExplorer(String path) async {
    if (!Platform.isWindows) return;
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      await Process.start('explorer', [path]);
    } catch (_) {}
  }

  Future<bool> importSwitchKeyFile(String sourcePath, String targetName) async {
    try {
      final src = File(sourcePath);
      if (!src.existsSync()) return false;
      final sep = Platform.pathSeparator;
      final destDir = Directory('$biosDir${sep}switch${sep}system');
      if (!destDir.existsSync()) {
        destDir.createSync(recursive: true);
      }
      await src.copy('${destDir.path}$sep$targetName');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> getSwitchFirmwareVersion() async {
    if (!isCoreInstalled('ue_switch')) return null;
    final cDir = File(coreBinaryPath('ue_switch')).parent.path;
    final bDir = biosDir;
    return Isolate.run(() {
      final lib = _openLibrary();
      if (lib == null) return null;
      final fn = lib.lookupFunction<_EmuSwitchFwGetNative, _EmuSwitchFwGetDart>(
        'emu_switch_get_firmware_version',
      );
      const cap = 256;
      final cPtr = cDir.toNativeUtf8();
      final bPtr = bDir.toNativeUtf8();
      final outBuf = calloc<Uint8>(cap);
      try {
        final len = fn(cPtr, bPtr, outBuf, cap);
        if (len <= 0) return null;
        return utf8.decode(outBuf.asTypedList(len)).trim();
      } catch (_) {
        return null;
      } finally {
        calloc.free(cPtr);
        calloc.free(bPtr);
        calloc.free(outBuf);
      }
    });
  }

  Future<({String? version, String? error})> installSwitchFirmware(
    String sourcePath,
  ) async {
    if (!isCoreInstalled('ue_switch')) {
      return (version: null, error: 'Motor do Switch não está instalado.');
    }
    String installSrc = sourcePath;
    Directory? tempExtractDir;
    try {
      if (sourcePath.toLowerCase().endsWith('.zip') && Platform.isWindows) {
        tempExtractDir = await Directory.systemTemp.createTemp('ue_sw_fw_');
        final escapedZip = sourcePath.replaceAll("'", "''");
        final escapedOut = tempExtractDir.path.replaceAll("'", "''");
        final res = await Process.run(
          'powershell',
          [
            '-NoProfile',
            '-Command',
            "Expand-Archive -Path '$escapedZip' -DestinationPath '$escapedOut' -Force",
          ],
        );
        if (res.exitCode != 0) {
          return (version: null, error: 'Falha ao extrair o arquivo .zip do firmware.');
        }
        installSrc = tempExtractDir.path;
      }
      final cDir = File(coreBinaryPath('ue_switch')).parent.path;
      final bDir = biosDir;
      return await Isolate.run(() {
        final lib = _openLibrary();
        if (lib == null) {
          return (version: null, error: 'bridge.dll não encontrada.');
        }
        final fn = lib.lookupFunction<_EmuSwitchFwInstallNative,
            _EmuSwitchFwInstallDart>('emu_switch_install_firmware');
        const cap = 512;
        final cPtr = cDir.toNativeUtf8();
        final bPtr = bDir.toNativeUtf8();
        final sPtr = installSrc.toNativeUtf8();
        final outBuf = calloc<Uint8>(cap);
        try {
          final len = fn(cPtr, bPtr, sPtr, outBuf, cap);
          if (len > 0) {
            final ver = utf8.decode(outBuf.asTypedList(len)).trim();
            return (version: ver.isEmpty ? 'Instalado' : ver, error: null);
          }
          if (len == -2) {
            final bytes = outBuf.asTypedList(256);
            final zeroIdx = bytes.indexOf(0);
            final msg = utf8
                .decode(zeroIdx >= 0 ? bytes.sublist(0, zeroIdx) : bytes)
                .trim();
            return (
              version: null,
              error: msg.isEmpty ? 'Falha ao instalar firmware.' : msg,
            );
          }
          return (version: null, error: 'Erro ao instalar firmware ($len).');
        } catch (e) {
          return (version: null, error: e.toString());
        } finally {
          calloc.free(cPtr);
          calloc.free(bPtr);
          calloc.free(sPtr);
          calloc.free(outBuf);
        }
      });
    } finally {
      try {
        if (tempExtractDir != null && tempExtractDir.existsSync()) {
          tempExtractDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    }
  }
}
