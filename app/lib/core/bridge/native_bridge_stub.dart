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
  String get coversDir => 'cache/covers';
  String coreBinaryPath(String coreId) => 'cores/${coreId}_libretro.dll';

  bool isCoreInstalled(String coreId) => false;
  Future<bool> installCore(String catalogJson, String coreId) async => false;
  bool removeCore(String coreId) => false;

  Future<int> startEmulation({
    required String corePath,
    required String romPath,
  }) async =>
      -1;

  bool launchStandalone(String exePath, String romPath) => false;
  Future<String?> fetchCover(String system, String title, String cacheKey) async => null;
  int validateBios(String path, String expectedMd5) => -1;
  bool biosExists(String fileName) => false;
  String biosFilePath(String fileName) => 'bios/$fileName';

  void stop() {}
  void pause() {}
  void resume() {}
  void reset() {}
  void sendInput(int port, int bitmask) {}
  int pollUiGamepad() => 0;
  (double lx, double ly, double rx, double ry) pollUiSticks() =>
      (0.0, 0.0, 0.0, 0.0);
  void setVolume(double volume) {}
  void setFastForward(double multiplier) {}
  void swapDisc(int discIndex) {}
  void saveState(String path) {}
  void loadState(String path) {}
  FrameData? pollFrame() => null;

  Future<List<String>> pickRomFiles() async => const <String>[];
  Future<String?> pickFolder() async => null;
  Future<String?> pickSingleFile({String title = 'Selecionar arquivo'}) async => null;
  Future<List<String>> scanFolderForRoms(String folderPath, Set<String> extensions) async =>
      const <String>[];
  Future<int> importBiosFile(String sourcePath, String targetFileName, String expectedMd5) async =>
      -1;
  Future<String?> loadLibraryJson() async => null;
  Future<void> saveLibraryJson(String json) async {}
  Future<String?> loadSettingsJson() async => null;
  Future<void> saveSettingsJson(String json) async {}
  Future<String?> loadProfileJson() async => null;
  Future<void> saveProfileJson(String json) async {}
  void setNextSystem(String system) {}
  Future<({Map<String, dynamic>? user, String? error})> raLoginPassword(
    String username,
    String password,
  ) async =>
      (user: null, error: 'Indisponível na Web');
  Future<({Map<String, dynamic>? user, String? error})> raLoginToken(
    String username,
    String token,
  ) async =>
      (user: null, error: 'Indisponível na Web');
  void raLogout() {}
  Map<String, dynamic>? raUserInfo() => null;
  void raSetHardcore(bool enabled) {}
  Map<String, dynamic>? raGameSummary() => null;
  List<Map<String, dynamic>> raPollEvents() => const <Map<String, dynamic>>[];
  Future<({Map<String, dynamic>? summary, String? error})> raPreviewGame(
    String system,
    String romPath,
  ) async =>
      (summary: null, error: 'Indisponível na Web');
  Future<String?> scaffoldEmuDeckFolders() async => null;
  Future<String?> backupSavesZip() async => null;
  Future<void> openFolderInExplorer(String path) async {}
  Future<String?> getSwitchFirmwareVersion() async => null;
  Future<({String? version, String? error})> installSwitchFirmware(String sourcePath) async =>
      (version: null, error: 'Indisponível na Web');
  Future<bool> importSwitchKeyFile(String sourcePath, String targetName) async => false;
}
