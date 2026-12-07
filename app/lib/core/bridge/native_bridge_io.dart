import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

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

typedef _EmuCopyFrameNative = Uint64 Function(
  Uint64 lastFrameId,
  Pointer<Uint8> outBuf,
  IntPtr outCap,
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

typedef _EmuIsCoreInstalledNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> coreId,
);
typedef _EmuIsCoreInstalledDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> coreId,
);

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

typedef _EmuRemoveCoreNative = Int32 Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> coreId,
);
typedef _EmuRemoveCoreDart = int Function(
  Pointer<Utf8> coresDir,
  Pointer<Utf8> coreId,
);

/// Ponte FFI nativa (`dart:ffi`) para carregar `bridge.dll` (Windows) ou `libbridge.so` (Android).
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  static const int _frameBufCap = 1024 * 1024 * 4; // 4 MB RGBA8888

  DynamicLibrary? _lib;
  bool _initialized = false;
  int _lastFrameId = 0;
  Pointer<Uint8>? _frameBuf;
  Pointer<Uint32>? _outW;
  Pointer<Uint32>? _outH;

  _EmuStartDart? _start;
  _EmuVoidDart? _stop;
  _EmuVoidDart? _pause;
  _EmuVoidDart? _resume;
  _EmuVoidDart? _reset;
  _EmuSendInputDart? _sendInput;
  _EmuSetFloatDart? _setVolume;
  _EmuSetFloatDart? _setFastForward;
  _EmuSwapDiscDart? _swapDisc;
  _EmuPathVoidDart? _saveState;
  _EmuPathVoidDart? _loadState;
  _EmuCopyFrameDart? _copyFrame;
  _EmuIsCoreInstalledDart? _isCoreInstalled;
  _EmuRemoveCoreDart? _removeCore;

  String get dataRootDir {
    final base = Platform.environment['LOCALAPPDATA'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.current.path;
    final dir = Directory('$base${Platform.pathSeparator}UniversalEmu');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir.path;
  }

  String get coresDir => _ensureSubdir('cores');
  String get biosDir => _ensureSubdir('bios');
  String get savesDir => _ensureSubdir('saves');

  String _ensureSubdir(String name) {
    final d = Directory('$dataRootDir${Platform.pathSeparator}$name');
    if (!d.existsSync()) {
      d.createSync(recursive: true);
    }
    return d.path;
  }

  String coreBinaryPath(String coreId) {
    final ext = Platform.isWindows
        ? 'dll'
        : Platform.isMacOS
            ? 'dylib'
            : 'so';
    return '$coresDir${Platform.pathSeparator}${coreId}_libretro.$ext';
  }

  bool get isAvailable {
    _ensureLoaded();
    return _lib != null;
  }

  static DynamicLibrary? _openLibrary() {
    if (Platform.isWindows) {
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
      final lib = _lib;
      if (lib != null) {
        _start = lib.lookupFunction<_EmuStartNative, _EmuStartDart>('emu_start');
        _stop = lib.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_stop');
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
            .lookupFunction<_EmuIsCoreInstalledNative, _EmuIsCoreInstalledDart>(
                'emu_is_core_installed');
        _removeCore = lib.lookupFunction<_EmuRemoveCoreNative, _EmuRemoveCoreDart>(
            'emu_remove_core');

        _frameBuf = calloc<Uint8>(_frameBufCap);
        _outW = calloc<Uint32>(1);
        _outH = calloc<Uint32>(1);
      }
    } catch (_) {
      _lib = null;
    }
  }

  bool isCoreInstalled(String coreId) {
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

  /// Baixa e extrai o core oficial `.dll`/`.so` em uma Isolate separada (não trava a UI).
  Future<bool> installCore(String catalogJson, String coreId) async {
    _ensureLoaded();
    if (_lib == null) return false;
    final targetCoresDir = coresDir;

    return Isolate.run(() {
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

  int startEmulation({
    required String corePath,
    required String romPath,
  }) {
    _ensureLoaded();
    final fn = _start;
    if (fn == null) return -1;
    _lastFrameId = 0;

    final corePtr = corePath.toNativeUtf8();
    final romPtr = romPath.toNativeUtf8();
    final sysPtr = biosDir.toNativeUtf8();
    final savPtr = savesDir.toNativeUtf8();
    try {
      return fn(corePtr, romPtr, sysPtr, savPtr);
    } finally {
      calloc.free(corePtr);
      calloc.free(romPtr);
      calloc.free(sysPtr);
      calloc.free(savPtr);
    }
  }

  void stop() {
    _ensureLoaded();
    _stop?.call();
    _lastFrameId = 0;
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

  FrameData? pollFrame() {
    _ensureLoaded();
    final fn = _copyFrame;
    final buf = _frameBuf;
    final outW = _outW;
    final outH = _outH;
    if (fn == null || buf == null || outW == null || outH == null) return null;

    final newId = fn(_lastFrameId, buf, _frameBufCap, outW, outH);
    if (newId == 0) return null;

    final w = outW.value;
    final h = outH.value;
    final byteLen = w * h * 4;
    if (w == 0 || h == 0 || byteLen > _frameBufCap) return null;

    _lastFrameId = newId;
    final copy = Uint8List.fromList(buf.asTypedList(byteLen));
    return FrameData(rgba: copy, width: w, height: h, frameId: newId);
  }

  /// Abre o seletor nativo de arquivos do Windows para o usuário escolher suas ROMs.
  Future<List<String>> pickRomFiles() async {
    if (!Platform.isWindows) return const <String>[];
    const script = r'''
Add-Type -AssemblyName System.Windows.Forms
$dlg = New-Object System.Windows.Forms.OpenFileDialog
$dlg.Title = "Selecionar Jogos (ROMs) - Universal Emu"
$dlg.Multiselect = $true
$dlg.Filter = "Todos os Jogos (*.gba;*.gb;*.gbc;*.nes;*.sfc;*.smc;*.n64;*.z64;*.v64;*.nds;*.3ds;*.md;*.gen;*.sms;*.gg;*.chd;*.cue;*.iso;*.cso;*.pbp;*.a26;*.a78;*.pce;*.ws;*.wsc;*.ngp;*.ngc;*.zip;*.7z)|*.gba;*.gb;*.gbc;*.nes;*.sfc;*.smc;*.n64;*.z64;*.v64;*.nds;*.3ds;*.md;*.gen;*.sms;*.gg;*.chd;*.cue;*.iso;*.cso;*.pbp;*.a26;*.a78;*.pce;*.ws;*.wsc;*.ngp;*.ngc;*.zip;*.7z|Todos os Arquivos (*.*)|*.*"
if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  $dlg.FileNames | ForEach-Object { Write-Output $_ }
}
''';
    try {
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-STA', '-Command', script],
      );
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

  Future<String?> loadLibraryJson() async {
    final file = File('$dataRootDir${Platform.pathSeparator}library.json');
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  Future<void> saveLibraryJson(String json) async {
    final file = File('$dataRootDir${Platform.pathSeparator}library.json');
    await file.writeAsString(json);
  }
}
