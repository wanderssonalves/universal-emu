import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../catalog/core_catalog_parser.dart';
import '../profile/player_profile.dart';
import '../theme/console_branding.dart';
import '../../features/cores/cores_screen.dart';
import '../../features/library/library_persistence.dart';
import '../../features/library/library_screen.dart';
import '../../features/library/rom_archive.dart';
import '../../features/library/rom_inspector.dart';

/// Controller responsible for ROM import/scanning, game CRUD, cover fetching,
/// core installation state, and library persistence.
class LibraryController extends ChangeNotifier {
  final BuildContext? Function() contextProvider;

  String catalogJson = '';
  List<CoreItem> catalog = const <CoreItem>[];
  Map<String, String> standaloneExes = <String, String>{};
  final Set<String> readyCoreIds = <String>{};
  final List<GameItem> games = <GameItem>[];

  bool _importing = false;
  bool showOnboarding = false;
  bool _disposed = false;

  LibraryController({required this.contextProvider});

  bool get _isAlive => !_disposed && contextProvider() != null;

  Set<String> get allAllowedExtensions => CatalogExtensions.derive(
        catalogJson: catalogJson,
        fallbackCatalog: catalog,
      )..addAll(RomInspector.archiveExtensions);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _showSnack(String message, {Duration? duration}) {
    final ctx = contextProvider();
    if (_disposed || ctx == null || !ctx.mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: duration ?? const Duration(seconds: 4),
        content: Text(message),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void setStandaloneExes(Map<String, String> map) {
    standaloneExes = map;
    _notify();
  }

  void _autoDetectHeavyStandaloneExes() {
    if (kIsWeb || !Platform.isWindows) return;
    final sep = Platform.pathSeparator;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final userProfile = Platform.environment['USERPROFILE'] ?? '';
    final candidates = <String, List<String>>{
      'ue_switch': [
        '$exeDir${sep}emulators${sep}ryujinx${sep}Ryujinx.exe',
        '$exeDir${sep}emulators${sep}eden${sep}eden.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}Pokemon_Emulacao${sep}01_Emuladores${sep}04_Switch_Ryujinx${sep}Ryujinx.exe',
      ],
      'ue_wiiu': [
        '$exeDir${sep}emulators${sep}cemu${sep}Cemu.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}Cemu${sep}Cemu_2.6${sep}Cemu.exe',
      ],
      'ue_vita': [
        '$exeDir${sep}emulators${sep}vita3k${sep}Vita3K.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}Vita3K${sep}Vita3K.exe',
      ],
      'ue_ps3': [
        '$exeDir${sep}emulators${sep}rpcs3${sep}rpcs3.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}RPCS3${sep}rpcs3.exe',
      ],
    };

    for (final entry in candidates.entries) {
      final existing = standaloneExes[entry.key];
      if (existing != null &&
          existing.isNotEmpty &&
          File(existing).existsSync()) {
        continue;
      }
      for (final path in entry.value) {
        if (File(path).existsSync()) {
          standaloneExes[entry.key] = path;
          break;
        }
      }
    }
  }

  Future<void> initData() async {
    await NativeBridge.instance.initPlatformStorage();
    try {
      catalogJson = await rootBundle.loadString('assets/cores_catalog.json');
    } catch (_) {}
    catalog = CoreCatalogParser.parse(catalogJson);

    await PlayerProfileStore.instance.load();

    final installed = <String>{};
    for (final c in catalog) {
      if (NativeBridge.instance.isCoreInstalled(c.id)) {
        installed.add(c.id);
      }
    }

    bool onboardingDone = false;
    final settingsRaw = await NativeBridge.instance.loadSettingsJson();
    if (settingsRaw != null && settingsRaw.isNotEmpty) {
      try {
        final map = jsonDecode(settingsRaw) as Map<String, dynamic>;
        onboardingDone = (map['onboardingCompleted'] as bool?) ?? false;
        final standalones =
            (map['standaloneExes'] as Map<String, dynamic>?)?.map(
                  (k, v) => MapEntry(k, v.toString()),
                ) ??
                {};
        standaloneExes = Map<String, String>.from(standalones);
        NativeBridge.instance
            .setHwAccel((map['hwAccelN64Psp'] as bool?) ?? false);
        final coreRes = map['coreResolutions'];
        if (coreRes is Map) {
          coreRes.forEach((k, v) {
            if (v is num) {
              NativeBridge.instance
                  .setCoreResolution(k.toString(), v.toInt().clamp(1, 3));
            }
          });
        }
      } catch (_) {}
    }

    if (!onboardingDone && _isAlive) {
      showOnboarding = true;
      _notify();
    }

    _autoDetectHeavyStandaloneExes();

    final savedJson = await NativeBridge.instance.loadLibraryJson();
    final loadResult = await LibraryPersistence.loadFromJson(
      savedJson,
      dataRootDir: NativeBridge.instance.dataRootDir,
    );
    final loadedGames = loadResult.games;

    if (_isAlive) {
      readyCoreIds
        ..clear()
        ..addAll(installed);
      games
        ..clear()
        ..addAll(loadedGames);
      _notify();

      if (loadResult.status == LibraryLoadStatus.corrupt) {
        final backupInfo = loadResult.backupPath != null
            ? ' Backup preservado em ${loadResult.backupPath}.'
            : '';
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showSnack(
            'library.json estava corrompido e não foi sobrescrito.$backupInfo',
            duration: const Duration(seconds: 8),
          );
        });
      }
      // Busca automaticamente capas que ainda estiverem faltando em jogos locais já salvos
      final missingCovers = loadedGames
          .where((g) => g.romPath != null && g.coverPath == null)
          .toList();
      if (missingCovers.isNotEmpty) {
        fetchCoversInBackground(missingCovers);
      }
      syncLibraryMilestones();
    }
  }

  void syncLibraryMilestones() {
    final realGames = games.where((g) => g.romPath != null).toList();
    final systems = realGames.map((g) => g.system).toSet();
    final totalSecs = realGames.fold<int>(0, (sum, g) => sum + g.playSeconds);
    PlayerProfileStore.instance.checkLibraryMilestones(
      realGamesCount: realGames.length,
      uniqueSystemsCount: systems.length,
      totalPlaySeconds: totalSecs,
    );
  }

  Future<void> persistGames() async {
    final realGames = games.where((g) => g.romPath != null).toList();
    final encoded = jsonEncode(realGames.map((g) => g.toJson()).toList());
    await NativeBridge.instance.saveLibraryJson(encoded);
  }

  Future<CoreItem?> _detectCoreForFile(
    String path,
    RomInspection inspection,
  ) async {
    final ext = RomInspector.extension(path);
    if (inspection.coreId != null) {
      for (final core in catalog) {
        if (core.id == inspection.coreId) return core;
      }
      return null;
    }
    final matches =
        catalog.where((core) => core.extensions.contains(ext)).toList();
    final ctx = contextProvider();
    if (matches.isEmpty || ctx == null || _disposed) return null;
    if (matches.length == 1) return matches.single;
    return showDialog<CoreItem>(
      context: ctx,
      builder: (dialog) => SimpleDialog(
        title: Text('Console de ${cleanTitleFromPath(path)}'),
        children: [
          for (final core in matches)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, core),
              child: Text(
                core.system == 'Nintendo Switch' ? core.name : core.system,
              ),
            ),
        ],
      ),
    );
  }

  String cleanTitleFromPath(String path) {
    final sep = path.replaceAll('/', '\\');
    final components = sep.split('\\');
    final fileName = components.last;
    if (fileName.toLowerCase() == 'title.tmd' && components.length > 1) {
      final package = components[components.length - 2];
      return package
          .split(RegExp(r'\.(?:USA|EUR|JPN|KOR)\.', caseSensitive: false))
          .first
          .replaceAll(RegExp(r'[._]'), ' ')
          .trim();
    }
    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    return stem.replaceAll('_', ' ').trim();
  }

  Future<void> fetchCoversInBackground(List<GameItem> targetGames) async {
    for (final game in targetGames) {
      if (game.coverPath != null) continue;
      final cover = await NativeBridge.instance.fetchCover(
        game.system,
        game.title,
        game.id,
      );
      if (cover != null && _isAlive) {
        final idx = games.indexWhere((g) => g.id == game.id);
        if (idx >= 0) {
          games[idx] = games[idx].copyWith(coverPath: cover);
          _notify();
          await persistGames();
        }
      }
    }
  }

  Future<int> importPaths(List<String> paths) async {
    if (paths.isEmpty || _importing) return 0;
    _importing = true;
    try {
      return await _addImportPaths(paths);
    } finally {
      _importing = false;
    }
  }

  Future<int> _addImportPaths(List<String> paths) async {
    final skipped = <String>[];
    final inspected = <String, RomInspection>{};
    final trackPaths = <String>{};
    final extensions = allAllowedExtensions;
    final storage = Directory(
      '${NativeBridge.instance.dataRootDir}'
      '${Platform.pathSeparator}roms${Platform.pathSeparator}imported',
    );

    Future<void> collect(String path) async {
      if (!extensions.contains(RomInspector.extension(path)) ||
          RomInspector.isSupportFile(path)) {
        return;
      }
      try {
        final inspection = await RomInspector.inspect(path);
        inspected[path] = inspection;
        for (final track in inspection.tracks) {
          trackPaths.add(await RomInspector.pathKey(track.path));
        }
      } on FormatException catch (error) {
        skipped.add('${RomInspector.fileName(path)}: ${error.message}');
      } on FileSystemException {
        skipped.add('${RomInspector.fileName(path)}: arquivo indisponível.');
      }
    }

    final uniquePaths = paths.toSet().toList();
    for (var i = 0; i < uniquePaths.length; i++) {
      final ctx = contextProvider();
      if (ctx == null || _disposed || !ctx.mounted) return 0;
      final path = uniquePaths[i];
      if (!RomInspector.archiveExtensions.contains(RomInspector.extension(path)) ||
          RomInspector.isSupportFile(path)) {
        await collect(path);
        continue;
      }

      final extraction = RomArchiveExtraction();
      final messenger = ScaffoldMessenger.of(ctx);
      messenger.removeCurrentSnackBar();
      final progress = messenger.showSnackBar(SnackBar(
        duration: const Duration(days: 1),
        content: Row(children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Extraindo ${i + 1}/${uniquePaths.length} · ${RomInspector.fileName(path)}',
            ),
          ),
        ]),
        action: SnackBarAction(label: 'Cancelar', onPressed: extraction.cancel),
      ));
      try {
        final before = inspected.length;
        final folder = await extraction.extract(path, storage);
        final extracted = await folder
            .list(recursive: true, followLinks: false)
            .where((entry) => entry is File)
            .map((entry) => entry.path)
            .toList();
        final hasVitaManifest = extracted.any(
          (file) => file.replaceAll('\\', '/').toLowerCase().endsWith('/sce_sys/param.sfo'),
        );
        if (hasVitaManifest && RomInspector.extension(path) == 'zip') {
          inspected[path] = const RomInspection(coreId: 'ue_vita');
          continue;
        }
        for (final file in extracted) {
          if (RomInspector.archiveExtensions.contains(RomInspector.extension(file))) {
            continue;
          }
          await collect(file);
        }
        if (inspected.length == before) {
          final hasWiiUContents = extracted.any(
            (file) => const {'app', 'h3'}.contains(RomInspector.extension(file)),
          );
          final reason = hasWiiUContents
              ? 'Pacote Wii U de instalação .app/.h3 sem title.tmd válido. Importe o pacote completo ou um arquivo .wua, .wud, .wux ou .rpx.'
              : 'Nenhum jogo reconhecido no pacote.';
          skipped.add('${RomInspector.fileName(path)}: $reason');
        }
      } on RomArchiveCancelled {
        break;
      } on FormatException catch (error) {
        skipped.add('${RomInspector.fileName(path)}: ${error.message}');
      } on FileSystemException {
        skipped.add('${RomInspector.fileName(path)}: verifique o espaço livre e as permissões.');
      } finally {
        if (_isAlive) progress.close();
      }
    }

    final existingPaths = <String>{};
    final pathsByName = <String, List<String>>{};
    Future<void> recordPath(String path, [String? key]) async {
      existingPaths.add(key ?? await RomInspector.pathKey(path));
      final name = RomInspector.fileName(path).toLowerCase();
      (pathsByName[name] ??= []).add(path);
    }

    for (final game in games) {
      if (game.romPath case final String path) await recordPath(path);
    }
    final added = <GameItem>[];
    for (final entry in inspected.entries) {
      final path = entry.key;
      final key = await RomInspector.pathKey(path);
      if (trackPaths.contains(key) || existingPaths.contains(key)) continue;
      final name = RomInspector.fileName(path).toLowerCase();
      var duplicate = false;
      for (final previous in pathsByName[name] ?? const <String>[]) {
        if (!await RomInspector.sameContent(path, previous)) continue;
        // A byte-identical descriptor may point at different data tracks.
        if (entry.value.tracks.isNotEmpty) {
          try {
            final original = await RomInspector.inspect(previous);
            if (original.tracks.length != entry.value.tracks.length) continue;
            var matchingTracks = true;
            for (var i = 0; i < original.tracks.length; i++) {
              if (!await RomInspector.sameContent(
                original.tracks[i].path,
                entry.value.tracks[i].path,
              )) {
                matchingTracks = false;
                break;
              }
            }
            if (!matchingTracks) continue;
          } on Exception {
            continue;
          }
        }
        duplicate = true;
        break;
      }
      if (duplicate) continue;
      final core = await _detectCoreForFile(path, entry.value);
      if (!_isAlive) return 0;
      if (core == null) continue;
      await recordPath(path, key);
      final brand = ConsoleBranding.of(core.id);
      final title = cleanTitleFromPath(path);
      final id = 'rom-${path.hashCode.abs()}';
      added.add(
        GameItem(
          id: id,
          title: title,
          system: core.system,
          coreId: core.id,
          coreName: core.name,
          romPath: path,
          coverPath: null,
          genre: brand.deviceCode,
          accent: brand.primary,
        ),
      );
    }

    if (!_isAlive) return 0;
    if (added.isNotEmpty) {
      games.removeWhere((g) => g.romPath == null);
      games.insertAll(0, added.reversed);
      _notify();

      // Busca capas em segundo plano sem travar a exibição dos jogos na biblioteca
      unawaited(() async {
        var changed = false;
        for (final g in added) {
          try {
            final cover = await NativeBridge.instance
                .fetchCover(g.system, g.title, g.id)
                .timeout(const Duration(seconds: 8));
            if (cover != null && cover.isNotEmpty && _isAlive) {
              final idx = games.indexWhere((x) => x.id == g.id);
              if (idx >= 0) {
                games[idx] = games[idx].copyWith(coverPath: cover);
                _notify();
                changed = true;
              }
            }
          } catch (_) {}
        }
        if (changed) {
          await persistGames();
        }
      }());
      await persistGames();
    }

    _showSnack(
      '${added.length} jogo(s) adicionado(s).'
      '${skipped.isEmpty ? '' : ' ${skipped.length} arquivo(s) ignorado(s): ${skipped.first}'}',
    );

    if (added.isNotEmpty) {
      fetchCoversInBackground(added);
      syncLibraryMilestones();
    }
    return added.length;
  }

  Future<int> scanFolder(String folderPath) async {
    final paths = await NativeBridge.instance.scanFolderForRoms(
      folderPath,
      allAllowedExtensions,
    );
    return importPaths(paths);
  }

  Future<void> onSessionFinished(String gameId, int addedSeconds) async {
    final idx = games.indexWhere((g) => g.id == gameId);
    if (idx < 0) return;
    final updated = games[idx].copyWith(
      playSeconds: games[idx].playSeconds + addedSeconds,
    );
    games.removeAt(idx);
    games.insert(0, updated);
    _notify();
    await persistGames();
    final totalSecs = games
        .where((g) => g.romPath != null)
        .fold<int>(0, (sum, g) => sum + g.playSeconds);
    await PlayerProfileStore.instance.awardPlaytimeXp(
      addedSeconds,
      totalPlaySeconds: totalSecs,
    );
  }

  void toggleFavorite(String gameId) {
    final idx = games.indexWhere((g) => g.id == gameId);
    if (idx < 0) return;
    games[idx] = games[idx].copyWith(favorite: !games[idx].favorite);
    _notify();
    persistGames();
  }

  void removeGame(String gameId) {
    games.removeWhere((g) => g.id == gameId);
    _notify();
    persistGames();
  }

  Future<void> pickCustomCover(String gameId) async {
    final path = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar capa do jogo',
    );
    if (path == null || path.isEmpty || !_isAlive) return;
    final idx = games.indexWhere((g) => g.id == gameId);
    if (idx < 0) return;
    games[idx] = games[idx].copyWith(coverPath: path);
    _notify();
    await persistGames();
  }

  Future<bool> ensureCoreReady(String coreId, String systemName) async {
    if (readyCoreIds.contains(coreId)) return true;
    if (!NativeBridge.instance.isAvailable || catalogJson.isEmpty) {
      return false;
    }

    final ok = await NativeBridge.instance.installCore(catalogJson, coreId);
    if (ok && _isAlive) {
      readyCoreIds.add(coreId);
      _notify();
    }
    return ok;
  }

  Future<bool> installCoreQuiet(String coreId) async {
    final ok = await NativeBridge.instance.installCore(catalogJson, coreId);
    if (ok && _isAlive) {
      readyCoreIds.add(coreId);
      _notify();
    }
    return ok;
  }

  Future<void> installOrUpdateCore(String coreId) async {
    final ok = await NativeBridge.instance.installCore(catalogJson, coreId);
    if (_isAlive) {
      if (ok) {
        readyCoreIds.add(coreId);
        _notify();
      }
      _showSnack(
        ok
            ? 'Motor $coreId instalado/atualizado com sucesso!'
            : 'Não foi possível baixar o motor $coreId.',
      );
    }
  }

  Future<void> removeCore(String coreId) async {
    NativeBridge.instance.removeCore(coreId);
    if (_isAlive) {
      readyCoreIds.remove(coreId);
      _notify();
      _showSnack('Motor $coreId removido.');
    }
  }

  Future<void> pickAndAddRomFiles() async {
    final paths = await NativeBridge.instance.pickRomFiles(
      allowedExtensions: allAllowedExtensions,
    );
    await importPaths(paths);
  }

  Future<void> completeOnboarding() async {
    showOnboarding = false;
    _notify();
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};
      map['onboardingCompleted'] = true;
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }
}
