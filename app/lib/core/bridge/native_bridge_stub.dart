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

enum SaveStateStatus {
  ok,
  pending,
  unsupported,
  diskError,
  incompatibleState,
  sessionClosed,
  coreFailed,
  timeout,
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

/// Stub seguro para Web (onde `dart:ffi` não existe).
class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  bool get isAvailable => false;
  String get dataRootDir => '.';
  String get coresDir => 'cores';
  String get biosDir => 'bios';
  String get savesDir => 'saves';
  String get cheatsDir => 'saves/cheats';
  String get coversDir => 'cache/covers';
  String coreBinaryPath(String coreId) => 'cores/${coreId}_libretro.dll';

  bool isCoreInstalled(String coreId) => false;
  Future<bool> installCore(String catalogJson, String coreId) async => false;
  bool removeCore(String coreId) => false;

  Future<({int code, String? message})> startEmulation({
    required String corePath,
    required String romPath,
  }) async =>
      (code: -1, message: null);

  bool launchStandalone(String exePath, String romPath) => false;
  ({int status, int elapsedSeconds}) pollStandaloneSession() =>
      (status: -1, elapsedSeconds: 0);
  Map<int, String> getPlayerAssignments() => const {};
  bool setPlayerAssignment(int port, String deviceName) => false;
  void setCoreResolution(String coreId, int scale) {}
  Future<String?> fetchCover(String system, String title, String cacheKey) async => null;
  int validateBios(String path, String expectedMd5) => -1;
  bool biosExists(String fileName) => false;
  String biosFilePath(String fileName) => 'bios/$fileName';

  void stop() {}
  Future<void> waitPendingSessionOps() async {}
  void pause() {}
  void resume() {}
  void reset() {}
  void sendInput(int port, int bitmask) {}
  bool sendAnalog(int port, double lx, double ly, double rx, double ry) => false;
  ({int strong, int weak})? pollRumble(int port) => null;
  Stream<Map<String, dynamic>> get androidGamepadEvents =>
      const Stream<Map<String, dynamic>>.empty();
  Future<List<Map<String, dynamic>>> listAndroidGamepads() async =>
      const <Map<String, dynamic>>[];
  Future<bool> setAndroidGamepadDeadzone(double deadzone) async => false;
  Future<bool> setAndroidRumble(
    int port,
    int strong,
    int weak, {
    bool fallbackToDeviceVibrator = true,
  }) async =>
      false;
  int pollUiGamepad() => 0;
  bool setAutoFrameskip(int mode) => false;
  bool setAudioBufferMs(int ms) => false;
  ({
    int audioUnderruns,
    int readbackSkips,
    int frameTimeUs,
    double targetFps,
  })? getPerfCounters() => null;
  (double lx, double ly, double rx, double ry) pollUiSticks() =>
      (0.0, 0.0, 0.0, 0.0);
  void setVolume(double volume) {}
  void setFastForward(double multiplier) {}
  bool rewindStep() => false;
  bool setRewindEnabled(bool enabled) => false;
  String? getCoreOptionsJson() => null;
  bool setCoreOption(String key, String value) => false;
  int cheatReset() => -1;
  int cheatSet(int index, bool enabled, String code) => -1;
  String getRecentLogs() => '';
  void logNativeMessage(int level, String message) {}
  void swapDisc(int discIndex) {}
  Future<void> initPlatformStorage() async {}
  void setSwitchMode({required bool docked, required int controllerProfile}) {}
  void triggerShakeOrTouch({bool shake = true, bool touch = true}) {}
  void setPointer({required bool pressed, required int x, required int y}) {}
  void setHwAccel(bool enabled) {}
  List<({int port, String name})> listInputDevices() => const [];
  int pollPortGamepad(int port) => 0;
  (double lx, double ly, double rx, double ry) pollPortSticks(int port) =>
      (0.0, 0.0, 0.0, 0.0);
  bool canSaveState() => false;
  int currentSessionId() => 0;
  void saveState(String path) {}
  void loadState(String path) {}
  Future<SaveStateResult> saveStateConfirmed(
    String path, {
    int expectedSessionId = 0,
    int timeoutMs = 5000,
  }) async =>
      const SaveStateResult(
        status: SaveStateStatus.unsupported,
        sessionId: 0,
        opId: 0,
        message: 'Indisponível na Web',
      );
  Future<SaveStateResult> loadStateConfirmed(
    String path, {
    int expectedSessionId = 0,
    int timeoutMs = 5000,
  }) async =>
      const SaveStateResult(
        status: SaveStateStatus.unsupported,
        sessionId: 0,
        opId: 0,
        message: 'Indisponível na Web',
      );
  FrameData? pollFrame() => null;

  Future<List<String>> pickRomFiles({Set<String>? allowedExtensions}) async =>
      const <String>[];
  Future<List<String>> pickBiosFiles({String title = 'Selecionar BIOS'}) async =>
      const <String>[];
  Future<List<String>> pickRomFolder({Set<String>? allowedExtensions}) async =>
      const <String>[];
  Stream<Map<String, dynamic>> get androidImportProgressStream =>
      const Stream<Map<String, dynamic>>.empty();
  Future<void> cancelAndroidImport() async {}
  Future<String?> pickFolder() async => null;
  Future<String?> pickSingleFile({
    String title = 'Selecionar arquivo',
    String? windowsFilter,
  }) async =>
      null;
  Future<String?> exportUserFile({
    required String sourcePath,
    required String suggestedName,
    String title = 'Exportar arquivo - Universal Emu',
  }) async =>
      null;
  Future<bool> exportDirectoryToZip(String sourceDir, String destZipPath) async =>
      false;
  Future<bool> extractZipIntoDir(String zipPath, String targetDir) async =>
      false;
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
  Future<String?> loadPerGameSettingsJson() async => null;
  Future<void> savePerGameSettingsJson(String json) async {}
  Future<String?> protectSecret(String plain) async => null;
  Future<String?> unprotectSecret(String cipherB64) async => null;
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
  Future<bool> importSavesZip(String zipPath) async => false;
  Future<void> openFolderInExplorer(String path) async {}
  Future<String?> getSwitchFirmwareVersion() async => null;
  Future<({String? version, String? error})> installSwitchFirmware(String sourcePath) async =>
      (version: null, error: 'Indisponível na Web');
  Future<bool> importSwitchKeyFile(String sourcePath, String targetName) async => false;
}
