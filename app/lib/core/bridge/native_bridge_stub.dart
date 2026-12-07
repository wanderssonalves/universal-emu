import 'dart:typed_data';

/// Stub seguro para Web (onde `dart:ffi` não existe).
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  bool get isAvailable => false;

  void stop() {}
  void pause() {}
  void resume() {}
  void reset() {}
  void sendInput(int port, int bitmask) {}
  void setVolume(double volume) {}
  void setFastForward(double multiplier) {}
  void swapDisc(int discIndex) {}
  Uint8List? pollFrameRgba() => null;
}
