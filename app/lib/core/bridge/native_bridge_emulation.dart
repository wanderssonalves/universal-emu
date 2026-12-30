part of 'native_bridge_io.dart';

extension NativeBridgeEmulation on NativeBridge {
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

  void stop() {
    _ensureLoaded();
    if (_lib == null) return;
    _sessionQueue = _sessionQueue
        .then((_) => Isolate.run(_stopCore))
        .catchError((Object error) => stderr.writeln(error));
    _lastFrameId = 0;
  }

  /// Aguarda a conclusão de operações pendentes da fila de sessão (ex.: flush
  /// de SRAM `.srm` durante `_stopCore`) antes de disparar upload na nuvem.
  Future<void> waitPendingSessionOps() => _sessionQueue;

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
    return _androidGamepadEventsStream ??= NativeBridge
        ._kAndroidGamepadEventsChannel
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
      final raw = await NativeBridge._kAndroidGamepadChannel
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
      final ok = await NativeBridge._kAndroidGamepadChannel.invokeMethod<bool>(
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
      final ok = await NativeBridge._kAndroidGamepadChannel.invokeMethod<bool>(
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

  /// Define modo de Auto-Frameskip / Readback Skip (`0=off`, `1=smart`, `2=aggressive`).
  bool setAutoFrameskip(int mode) {
    _ensureLoaded();
    final fn = _setAutoFrameskip;
    if (fn == null) return false;
    return fn(mode.clamp(0, 2)) == 0;
  }

  /// Define o alvo dinâmico do buffer de áudio em ms (`32..180`).
  bool setAudioBufferMs(int ms) {
    _ensureLoaded();
    final fn = _setAudioBufferMs;
    if (fn == null) return false;
    return fn(ms.clamp(32, 180)) == 0;
  }

  /// Lê contadores numéricos lock-free do motor Rust (sem JSON nem alocações).
  ({
    int audioUnderruns,
    int readbackSkips,
    int frameTimeUs,
    double targetFps,
  })? getPerfCounters() {
    _ensureLoaded();
    final fn = _getPerfCounters;
    final uPtr = _perfUnderrunsBuf;
    final sPtr = _perfReadbackSkipsBuf;
    final fPtr = _perfFrameUsBuf;
    final tPtr = _perfTargetFpsMilliBuf;
    if (fn == null || uPtr == null || sPtr == null || fPtr == null || tPtr == null) {
      return null;
    }
    if (fn(uPtr, sPtr, fPtr, tPtr) != 0) return null;
    return (
      audioUnderruns: uPtr.value,
      readbackSkips: sPtr.value,
      frameTimeUs: fPtr.value,
      targetFps: tPtr.value / 1000.0,
    );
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

({int code, String? message}) _startCore(
  String corePath,
  String romPath,
  String system,
  String saves,
) {
  final lib = NativeBridge._openLibrary();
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

void _stopCore() {
  final lib = NativeBridge._openLibrary();
  lib?.lookupFunction<_EmuVoidNative, _EmuVoidDart>('emu_stop')();
}

SaveStateResult _stateExCall(
  String symbol,
  String path,
  int expectedSessionId,
  int timeoutMs,
) {
  final lib = NativeBridge._openLibrary();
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
