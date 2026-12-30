part of 'native_bridge_io.dart';

const MethodChannel _kAndroidChannel = MethodChannel('universal_emu/android');
const EventChannel _kAndroidImportProgressChannel =
    EventChannel('universal_emu/android_import_progress');

extension NativeBridgeStorage on NativeBridge {
  /// Stream de progresso da importação SAF no Android
  /// (`current`, `total`, `fileName`, `percent`, `done`, `cancelled`, `error`).
  /// Retorna stream vazia em plataformas não-Android.
  Stream<Map<String, dynamic>> get androidImportProgressStream {
    if (!Platform.isAndroid) {
      return const Stream<Map<String, dynamic>>.empty();
    }
    return _androidImportProgressStream ??= _kAndroidImportProgressChannel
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
      await _kAndroidChannel.invokeMethod<void>('cancelImport');
    } catch (_) {}
  }

  /// Inicializa os diretórios nativos no Android via MethodChannel (`filesDir` e `nativeLibraryDir`).
  Future<void> initPlatformStorage() async {
    if (!Platform.isAndroid || _androidDataDir != null) return;
    try {
      final dir = await _kAndroidChannel.invokeMethod<String>('getAppFilesDir');
      if (dir != null && dir.isNotEmpty) {
        _androidDataDir = dir;
      }
      final nativeDir =
          await _kAndroidChannel.invokeMethod<String>('getNativeLibDir');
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
  String get cheatsDir => _ensureSubdir('saves${Platform.pathSeparator}cheats');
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

  String biosFilePath(String relativePath) {
    final normalized = relativePath
        .replaceAll('/', Platform.pathSeparator)
        .replaceAll('\\', Platform.pathSeparator);
    return '$biosDir${Platform.pathSeparator}$normalized';
  }

  bool biosExists(String relativePath) =>
      File(biosFilePath(relativePath)).existsSync();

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
    String targetRelativePath,
    String expectedMd5,
  ) async {
    try {
      final dest = biosFilePath(targetRelativePath);
      final destFile = File(dest);
      if (!destFile.parent.existsSync()) {
        destFile.parent.createSync(recursive: true);
      }
      await File(sourcePath).copy(dest);
      if (expectedMd5.trim().isEmpty) {
        return destFile.existsSync() && destFile.lengthSync() > 0 ? 1 : 0;
      }
      return validateBios(dest, expectedMd5);
    } catch (_) {
      return -1;
    }
  }

  /// Baixa a capa oficial do jogo via `libretro-thumbnails` em Isolate separada.
  Future<String?> fetchCover(
    String system,
    String title,
    String cacheKey,
  ) async {
    _ensureLoaded();
    if (_lib == null) return null;
    final root = coversDir;

    return Isolate.run(() {
      try {
        final lib = NativeBridge._openLibrary();
        if (lib == null) return null;
        final fn = lib.lookupFunction<_EmuFetchCoverNative, _EmuFetchCoverDart>(
            'emu_fetch_cover');
        final rootPtr = root.toNativeUtf8();
        final sysPtr = system.toNativeUtf8();
        final titlePtr = title.toNativeUtf8();
        final keyPtr = cacheKey.toNativeUtf8();
        final outBuf = calloc<Uint8>(_kCoverPathBufCap);
        try {
          final len = fn(
            rootPtr,
            sysPtr,
            titlePtr,
            keyPtr,
            outBuf,
            _kCoverPathBufCap,
          );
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

  Future<List<String>> pickRomFiles({Set<String>? allowedExtensions}) async {
    if (Platform.isAndroid) {
      try {
        final list =
            await _kAndroidChannel.invokeListMethod<String>('pickRomFiles');
        return list ?? const <String>[];
      } on PlatformException catch (e) {
        if (e.code == 'INSUFFICIENT_STORAGE') rethrow;
        return const <String>[];
      } catch (_) {
        return const <String>[];
      }
    }
    if (!Platform.isWindows) return const <String>[];
    final extPatterns =
        (allowedExtensions != null && allowedExtensions.isNotEmpty)
            ? allowedExtensions
                .map(
                  (e) => e
                      .trim()
                      .toLowerCase()
                      .replaceAll(RegExp(r'[^a-z0-9]'), ''),
                )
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

  Future<List<String>> pickRomFolder({Set<String>? allowedExtensions}) async {
    if (Platform.isAndroid) {
      try {
        final list = await _kAndroidChannel.invokeListMethod<String>(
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
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-STA', '-Command', script],
      );
      if (result.exitCode != 0) return null;
      final path = result.stdout.toString().trim();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> pickBiosFiles({
    String title = 'Selecionar arquivos de BIOS - Universal Emu',
  }) async {
    if (Platform.isAndroid) {
      try {
        final list =
            await _kAndroidChannel.invokeListMethod<String>('pickBiosFiles');
        return list ?? const <String>[];
      } catch (_) {
        return const <String>[];
      }
    }
    if (!Platform.isWindows) return const <String>[];
    final safeTitle = title.replaceAll('"', '');
    final script = '''
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.Title = "$safeTitle"
\$dlg.Multiselect = \$true
\$dlg.Filter = "BIOS e Firmware (*.bin;*.rom;*.pup;*.keys;*.txt)|*.bin;*.rom;*.pup;*.keys;*.txt|Todos os Arquivos (*.*)|*.*"
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  \$dlg.FileNames | ForEach-Object { Write-Output \$_ }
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

  Future<String?> pickSingleFile({
    String title = 'Selecionar arquivo',
    String? windowsFilter,
  }) async {
    if (Platform.isAndroid) {
      try {
        final path =
            await _kAndroidChannel.invokeMethod<String>('pickSingleFile');
        return (path != null && path.trim().isNotEmpty) ? path.trim() : null;
      } catch (_) {
        return null;
      }
    }
    if (!Platform.isWindows) return null;
    final safeTitle = title.replaceAll('"', '');
    final filterLine = windowsFilter != null && windowsFilter.isNotEmpty
        ? '\$dlg.Filter = "${windowsFilter.replaceAll('"', '')}"'
        : '';
    final script = '''
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.Title = "$safeTitle"
\$dlg.Multiselect = \$false
$filterLine
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  Write-Output \$dlg.FileName
}
''';
    try {
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-STA', '-Command', script],
      );
      if (result.exitCode != 0) return null;
      final path = result.stdout.toString().trim();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  /// Exporta um arquivo local para um destino escolhido pelo usuário
  /// (SAF `CreateDocument` no Android ou `SaveFileDialog` no Windows).
  Future<String?> exportUserFile({
    required String sourcePath,
    required String suggestedName,
    String title = 'Exportar arquivo - Universal Emu',
  }) async {
    final src = File(sourcePath);
    if (!src.existsSync()) return null;

    if (Platform.isAndroid) {
      try {
        return await _kAndroidChannel.invokeMethod<String>(
          'exportFile',
          <String, dynamic>{
            'sourcePath': sourcePath,
            'suggestedName': suggestedName,
          },
        );
      } catch (_) {
        return null;
      }
    }

    if (Platform.isWindows) {
      final safeTitle = title.replaceAll('"', '');
      final safeSuggested =
          suggestedName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final dot = safeSuggested.lastIndexOf('.');
      final ext = dot > 0 ? safeSuggested.substring(dot + 1) : '';
      final filter = ext.isNotEmpty
          ? 'Arquivo (${ext.toUpperCase()}) (*.$ext)|*.$ext|Todos os Arquivos (*.*)|*.*'
          : 'Todos os Arquivos (*.*)|*.*';
      final profile = Platform.environment['USERPROFILE'] ?? dataRootDir;
      final downloads = '$profile${Platform.pathSeparator}Downloads';
      final script = '''
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.SaveFileDialog
\$dlg.Title = "$safeTitle"
\$dlg.FileName = "$safeSuggested"
\$dlg.Filter = "$filter"
if (Test-Path "$downloads") { \$dlg.InitialDirectory = "$downloads" }
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  Write-Output \$dlg.FileName
}
''';
      try {
        final result = await Process.run(
          'powershell',
          ['-NoProfile', '-STA', '-Command', script],
        );
        if (result.exitCode != 0) return null;
        final destPath = result.stdout.toString().trim();
        if (destPath.isEmpty) return null;
        final destFile = File(destPath);
        await destFile.parent.create(recursive: true);
        await src.copy(destFile.path);
        return destFile.path;
      } catch (_) {
        return null;
      }
    }

    try {
      final home = Platform.environment['HOME'] ?? dataRootDir;
      final dest = File(
        '$home${Platform.pathSeparator}Downloads${Platform.pathSeparator}$suggestedName',
      );
      await dest.parent.create(recursive: true);
      await src.copy(dest.path);
      return dest.path;
    } catch (_) {
      return null;
    }
  }

  /// Compacta uma pasta em um arquivo `.zip` usando `emu_export_saves_zip` (Rust FFI).
  Future<bool> exportDirectoryToZip(String sourceDir, String destZipPath) async {
    _ensureLoaded();
    if (_lib != null) {
      final ok = await Isolate.run(() {
        try {
          final lib = NativeBridge._openLibrary();
          if (lib == null || !lib.providesSymbol('emu_export_saves_zip')) {
            return false;
          }
          final fn = lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>(
            'emu_export_saves_zip',
          );
          final srcPtr = sourceDir.toNativeUtf8();
          final dstPtr = destZipPath.toNativeUtf8();
          try {
            return fn(srcPtr, dstPtr) >= 0;
          } finally {
            calloc.free(srcPtr);
            calloc.free(dstPtr);
          }
        } catch (_) {
          return false;
        }
      });
      if (ok && File(destZipPath).existsSync()) return true;
    }

    if (Platform.isWindows) {
      try {
        final escapedSrc = sourceDir.replaceAll("'", "''");
        final escapedDest = destZipPath.replaceAll("'", "''");
        final cmd =
            "Compress-Archive -Path '$escapedSrc\\*' -DestinationPath '$escapedDest' -Force";
        final result = await Process.run(
          'powershell',
          ['-NoProfile', '-Command', cmd],
        );
        return result.exitCode == 0 && File(destZipPath).existsSync();
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  /// Extrai um arquivo `.zip` para `targetDir` com proteção contra Zip Slip via FFI.
  Future<bool> extractZipIntoDir(String zipPath, String targetDir) async {
    _ensureLoaded();
    if (_lib == null) return false;
    return Isolate.run(() {
      try {
        final lib = NativeBridge._openLibrary();
        if (lib == null || !lib.providesSymbol('emu_import_saves_zip')) {
          return false;
        }
        final fn = lib.lookupFunction<_EmuTwoStrIntNative, _EmuTwoStrIntDart>(
          'emu_import_saves_zip',
        );
        final dirPtr = targetDir.toNativeUtf8();
        final zipPtr = zipPath.toNativeUtf8();
        try {
          return fn(dirPtr, zipPtr) >= 0;
        } finally {
          calloc.free(dirPtr);
          calloc.free(zipPtr);
        }
      } catch (_) {
        return false;
      }
    });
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

  Future<String?> loadPerGameSettingsJson() async {
    final file =
        File('$dataRootDir${Platform.pathSeparator}per_game_settings.json');
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  Future<void> savePerGameSettingsJson(String json) async {
    final file =
        File('$dataRootDir${Platform.pathSeparator}per_game_settings.json');
    await file.writeAsString(json);
  }

  /// Protege um segredo UTF-8 usando a camada criptográfica nativa
  /// (Windows DPAPI via FFI ou Android Keystore AES-GCM via MethodChannel).
  /// Retorna texto cifrado em Base64 ou `null` quando indisponível.
  Future<String?> protectSecret(String plain) async {
    if (Platform.isAndroid) {
      try {
        final res = await _kAndroidChannel.invokeMethod<String>(
          'protectSecret',
          <String, dynamic>{'plain': plain},
        );
        return (res != null && res.isNotEmpty) ? res : null;
      } catch (_) {
        return null;
      }
    }
    if (!Platform.isWindows) return null;
    _ensureLoaded();
    final lib = _lib;
    if (lib == null || !lib.providesSymbol('emu_protect_secret')) {
      return null;
    }
    final fn = lib.lookupFunction<_EmuSecretOpNative, _EmuSecretOpDart>(
      'emu_protect_secret',
    );
    final inPtr = plain.toNativeUtf8();
    final outBuf = calloc<Uint8>(_kSecretBufCap);
    try {
      final len = fn(inPtr, outBuf, _kSecretBufCap);
      if (len < 0) return null;
      if (len == 0) return '';
      return utf8.decode(outBuf.asTypedList(len));
    } catch (_) {
      return null;
    } finally {
      calloc.free(inPtr);
      calloc.free(outBuf);
    }
  }

  /// Desprotege um segredo em Base64 previamente cifrado por [protectSecret].
  /// Retorna o texto UTF-8 original ou `null` em erro/indisponibilidade.
  Future<String?> unprotectSecret(String cipherB64) async {
    if (Platform.isAndroid) {
      try {
        final res = await _kAndroidChannel.invokeMethod<String>(
          'unprotectSecret',
          <String, dynamic>{'cipher': cipherB64},
        );
        return res;
      } catch (_) {
        return null;
      }
    }
    if (!Platform.isWindows) return null;
    _ensureLoaded();
    final lib = _lib;
    if (lib == null || !lib.providesSymbol('emu_unprotect_secret')) {
      return null;
    }
    final fn = lib.lookupFunction<_EmuSecretOpNative, _EmuSecretOpDart>(
      'emu_unprotect_secret',
    );
    final inPtr = cipherB64.toNativeUtf8();
    final outBuf = calloc<Uint8>(_kSecretBufCap);
    try {
      final len = fn(inPtr, outBuf, _kSecretBufCap);
      if (len < 0) return null;
      if (len == 0) return '';
      return utf8.decode(outBuf.asTypedList(len));
    } catch (_) {
      return null;
    } finally {
      calloc.free(inPtr);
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
        final sysDir =
            Directory('${romsRoot.path}${Platform.pathSeparator}${entry.key}');
        if (!sysDir.existsSync()) {
          sysDir.createSync(recursive: true);
        }
        final infoFile =
            File('${sysDir.path}${Platform.pathSeparator}systeminfo.txt');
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
    try {
      final src = savesDir;
      final srcDir = Directory(src);
      if (!srcDir.existsSync()) return null;
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final ts =
          '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
      final fileName = 'UniversalEmu_Saves_Backup_$ts.zip';

      if (Platform.isAndroid) {
        final tmpZip = File(
          '${Directory.systemTemp.path}${Platform.pathSeparator}$fileName',
        );
        try {
          final zipped = await exportDirectoryToZip(src, tmpZip.path);
          if (!zipped || !tmpZip.existsSync()) return null;
          return await exportUserFile(
            sourcePath: tmpZip.path,
            suggestedName: fileName,
          );
        } finally {
          if (tmpZip.existsSync()) {
            try {
              await tmpZip.delete();
            } catch (_) {}
          }
        }
      }

      final profile = Platform.environment['USERPROFILE'] ??
          Platform.environment['HOME'] ??
          dataRootDir;
      final downloads = Directory('$profile${Platform.pathSeparator}Downloads');
      if (!downloads.existsSync()) {
        downloads.createSync(recursive: true);
      }
      final zipPath = '${downloads.path}${Platform.pathSeparator}$fileName';
      final ok = await exportDirectoryToZip(src, zipPath);
      return ok ? zipPath : null;
    } catch (_) {
      return null;
    }
  }

  /// Restaura saves a partir de um backup `.zip` validado contra Zip Slip via bridge nativa.
  Future<bool> importSavesZip(String zipPath) =>
      extractZipIntoDir(zipPath, savesDir);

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
      final lib = NativeBridge._openLibrary();
      if (lib == null) return null;
      final fn = lib.lookupFunction<_EmuSwitchFwGetNative, _EmuSwitchFwGetDart>(
        'emu_switch_get_firmware_version',
      );
      final cPtr = cDir.toNativeUtf8();
      final bPtr = bDir.toNativeUtf8();
      final outBuf = calloc<Uint8>(_kSwitchFwVersionBufCap);
      try {
        final len = fn(cPtr, bPtr, outBuf, _kSwitchFwVersionBufCap);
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
          return (
            version: null,
            error: 'Falha ao extrair o arquivo .zip do firmware.',
          );
        }
        installSrc = tempExtractDir.path;
      }
      final cDir = File(coreBinaryPath('ue_switch')).parent.path;
      final bDir = biosDir;
      return await Isolate.run(() {
        final lib = NativeBridge._openLibrary();
        if (lib == null) {
          return (version: null, error: 'bridge.dll não encontrada.');
        }
        final fn = lib.lookupFunction<_EmuSwitchFwInstallNative,
            _EmuSwitchFwInstallDart>('emu_switch_install_firmware');
        final cPtr = cDir.toNativeUtf8();
        final bPtr = bDir.toNativeUtf8();
        final sPtr = installSrc.toNativeUtf8();
        final outBuf = calloc<Uint8>(_kSwitchFwInstallBufCap);
        try {
          final len = fn(cPtr, bPtr, sPtr, outBuf, _kSwitchFwInstallBufCap);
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
