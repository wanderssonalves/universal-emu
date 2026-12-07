import 'dart:typed_data';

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

/// Stub seguro para Web (onde `dart:ffi` não existe).
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  bool get isAvailable => false;
  String get dataRootDir => '.';
  String get coresDir => 'cores';
  String get biosDir => 'bios';
  String get savesDir => 'saves';
  String coreBinaryPath(String coreId) => 'cores/${coreId}_libretro.dll';

  bool isCoreInstalled(String coreId) => false;
  Future<bool> installCore(String catalogJson, String coreId) async => false;
  bool removeCore(String coreId) => false;

  int startEmulation({
    required String corePath,
    required String romPath,
  }) =>
      -1;

  void stop() {}
  void pause() {}
  void resume() {}
  void reset() {}
  void sendInput(int port, int bitmask) {}
  void setVolume(double volume) {}
  void setFastForward(double multiplier) {}
  void swapDisc(int discIndex) {}
  void saveState(String path) {}
  void loadState(String path) {}
  FrameData? pollFrame() => null;

  Future<List<String>> pickRomFiles() async => const <String>[];
  Future<String?> loadLibraryJson() async => null;
  Future<void> saveLibraryJson(String json) async {}
}
