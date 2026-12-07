import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

typedef _EmuStopNative = Void Function();
typedef _EmuStopDart = void Function();

typedef _EmuSendInputNative = Void Function(Uint32 port, Uint16 bitmask);
typedef _EmuSendInputDart = void Function(int port, int bitmask);

typedef _EmuSetFloatNative = Void Function(Float value);
typedef _EmuSetFloatDart = void Function(double value);

typedef _EmuSwapDiscNative = Void Function(Uint32 discIndex);
typedef _EmuSwapDiscDart = void Function(int discIndex);

/// Ponte FFI nativa (`dart:ffi`) para carregar `bridge.dll` (Windows) ou `libbridge.so` (Android).
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  DynamicLibrary? _lib;
  bool _initialized = false;

  _EmuStopDart? _stop;
  _EmuStopDart? _pause;
  _EmuStopDart? _resume;
  _EmuStopDart? _reset;
  _EmuSendInputDart? _sendInput;
  _EmuSetFloatDart? _setVolume;
  _EmuSetFloatDart? _setFastForward;
  _EmuSwapDiscDart? _swapDisc;

  bool get isAvailable {
    _ensureLoaded();
    return _lib != null;
  }

  void _ensureLoaded() {
    if (_initialized) return;
    _initialized = true;

    try {
      if (Platform.isWindows) {
        _lib = DynamicLibrary.open('bridge.dll');
      } else if (Platform.isAndroid || Platform.isLinux) {
        _lib = DynamicLibrary.open('libbridge.so');
      } else if (Platform.isMacOS) {
        _lib = DynamicLibrary.open('libbridge.dylib');
      }

      final lib = _lib;
      if (lib != null) {
        _stop = lib.lookupFunction<_EmuStopNative, _EmuStopDart>('emu_stop');
        _pause = lib.lookupFunction<_EmuStopNative, _EmuStopDart>('emu_pause');
        _resume = lib.lookupFunction<_EmuStopNative, _EmuStopDart>('emu_resume');
        _reset = lib.lookupFunction<_EmuStopNative, _EmuStopDart>('emu_reset');
        _sendInput = lib.lookupFunction<_EmuSendInputNative, _EmuSendInputDart>('emu_send_input');
        _setVolume = lib.lookupFunction<_EmuSetFloatNative, _EmuSetFloatDart>('emu_set_volume');
        _setFastForward =
            lib.lookupFunction<_EmuSetFloatNative, _EmuSetFloatDart>('emu_set_fast_forward');
        _swapDisc = lib.lookupFunction<_EmuSwapDiscNative, _EmuSwapDiscDart>('emu_swap_disc');
      }
    } catch (_) {
      _lib = null;
    }
  }

  void stop() {
    _ensureLoaded();
    _stop?.call();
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

  Uint8List? pollFrameRgba() => null;
}
