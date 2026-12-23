part of 'native_bridge_io.dart';

extension NativeBridgeCores on NativeBridge {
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

  static List<String> _resolveAndroidBinaryStems(String coreId) {
    switch (coreId) {
      case 'mupen64plus_next':
        return const ['mupen64plus_next_gles3', 'mupen64plus_next'];
      case 'pcsx2':
        return const ['play', 'pcsx2', 'lrps2'];
      default:
        final alias = _resolveBinaryStem(coreId);
        return alias == coreId ? [coreId] : [coreId, alias];
    }
  }

  String coreBinaryPath(String coreId) {
    final aliasStem = _resolveBinaryStem(coreId);
    if (Platform.isAndroid) {
      final androidStems = _resolveAndroidBinaryStems(coreId);
      if (_androidNativeLibDir != null && _androidNativeLibDir!.isNotEmpty) {
        for (final stem in androidStems) {
          final candidate =
              '$_androidNativeLibDir/lib${stem}_libretro_android.so';
          if (File(candidate).existsSync()) return candidate;
        }
      }
      for (final stem in androidStems) {
        final userCandidate = '$coresDir/${stem}_libretro_android.so';
        if (File(userCandidate).existsSync()) return userCandidate;
        final userLibCandidate = '$coresDir/lib${stem}_libretro_android.so';
        if (File(userLibCandidate).existsSync()) return userLibCandidate;
      }
    }
    final ext = Platform.isWindows
        ? 'dll'
        : Platform.isMacOS
            ? 'dylib'
            : 'so';
    final primaryName = '${coreId}_libretro.$ext';
    final primaryBundled =
        '$bundledCoresDir${Platform.pathSeparator}$primaryName';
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

  bool isCoreInstalled(String coreId) {
    final sep = Platform.pathSeparator;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final userProfile = Platform.environment['USERPROFILE'] ?? '';
    if (coreId == 'ue_switch') {
      return File('$exeDir${sep}emulators${sep}ryujinx${sep}Ryujinx.exe')
              .existsSync() ||
          File('$exeDir${sep}emulators${sep}eden${sep}eden.exe').existsSync() ||
          (userProfile.isNotEmpty &&
              File('$userProfile${sep}Downloads${sep}Pokemon_Emulacao${sep}01_Emuladores${sep}04_Switch_Ryujinx${sep}Ryujinx.exe')
                  .existsSync());
    }
    if (coreId == 'ue_ps3') {
      return File('$exeDir${sep}emulators${sep}rpcs3${sep}rpcs3.exe')
              .existsSync() ||
          (userProfile.isNotEmpty &&
              File('$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}RPCS3${sep}rpcs3.exe')
                  .existsSync());
    }
    if (coreId == 'ue_wiiu') {
      return File('$exeDir${sep}emulators${sep}cemu${sep}Cemu.exe')
              .existsSync() ||
          (userProfile.isNotEmpty &&
              File('$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}Cemu${sep}Cemu_2.6${sep}Cemu.exe')
                  .existsSync());
    }
    if (coreId == 'ue_vita') {
      return File('$exeDir${sep}emulators${sep}vita3k${sep}Vita3K.exe')
              .existsSync() ||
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
          final lib = NativeBridge._openLibrary();
          if (lib == null) return false;
          final fn =
              lib.lookupFunction<_EmuInstallCoreNative, _EmuInstallCoreDart>(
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

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20);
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

        final tmpZip =
            File('${dir.path}${Platform.pathSeparator}_tmp_$coreId.zip');
        await tmpZip.writeAsBytes(bytes, flush: true);
        final extractRoot =
            Directory('${dir.path}${Platform.pathSeparator}_extract_$coreId');
        try {
          final folder =
              await RomArchiveExtraction().extract(tmpZip.path, extractRoot);
          final ext = Platform.isWindows ? '.dll' : '.so';
          await for (final entity
              in folder.list(recursive: true, followLinks: false)) {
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
}
