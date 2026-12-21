part of 'native_bridge_io.dart';

extension NativeBridgeRetroAchievements on NativeBridge {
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
    return Isolate.run(
      () => _raTwoArgCall('emu_ra_login_password', username, password),
    ).then((res) => (user: res.data, error: res.error));
  }

  Future<({Map<String, dynamic>? user, String? error})> raLoginToken(
    String username,
    String token,
  ) {
    return Isolate.run(
      () => _raTwoArgCall('emu_ra_login_token', username, token),
    ).then((res) => (user: res.data, error: res.error));
  }

  Future<({Map<String, dynamic>? summary, String? error})> raPreviewGame(
    String system,
    String romPath,
  ) {
    return Isolate.run(
      () => _raTwoArgCall('emu_ra_preview_game', system, romPath),
    ).then((res) => (summary: res.data, error: res.error));
  }

  void raLogout() {
    _ensureLoaded();
    _raLogout?.call();
  }

  void raSetHardcore(bool enabled) {
    _ensureLoaded();
    _raSetHardcore?.call(enabled ? 1 : 0);
  }

  Map<String, dynamic>? _raReadJson(
    _EmuRaReadDart? fn, {
    int cap = _kRaLargeBufCap,
  }) {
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
    return _raReadJson(_raUserInfo, cap: _kRaUserInfoBufCap);
  }

  Map<String, dynamic>? raGameSummary() {
    _ensureLoaded();
    return _raReadJson(_raGameSummary, cap: _kRaLargeBufCap);
  }

  List<Map<String, dynamic>> raPollEvents() {
    _ensureLoaded();
    final fn = _raPollEvents;
    if (fn == null) return const <Map<String, dynamic>>[];
    final outBuf = calloc<Uint8>(_kRaEventsBufCap);
    try {
      final len = fn(outBuf, _kRaEventsBufCap);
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
}

({Map<String, dynamic>? data, String? error}) _raTwoArgCall(
  String symbol,
  String a,
  String b,
) {
  final lib = NativeBridge._openLibrary();
  if (lib == null) return (data: null, error: 'bridge.dll não encontrada');
  final fn = lib.lookupFunction<_EmuRaLoginNative, _EmuRaLoginDart>(symbol);
  final aPtr = a.toNativeUtf8();
  final bPtr = b.toNativeUtf8();
  final outBuf = calloc<Uint8>(_kRaLargeBufCap);
  try {
    final len = fn(aPtr, bPtr, outBuf, _kRaLargeBufCap);
    if (len > 0) {
      final raw = utf8.decode(outBuf.asTypedList(len));
      return (data: jsonDecode(raw) as Map<String, dynamic>, error: null);
    }
    if (len == -2) {
      final bytes = outBuf.asTypedList(1024);
      final zeroIdx = bytes.indexOf(0);
      final msg = utf8
          .decode(zeroIdx >= 0 ? bytes.sublist(0, zeroIdx) : bytes)
          .trim();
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
