import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/cloud/cloud_sync_manifest.dart';
import 'package:universal_emu/core/cloud/cloud_sync_service.dart';
import 'package:universal_emu/core/cloud/google_drive_client.dart';

class _MemDriveEntry {
  final String id;
  final String parentId;
  final String name;
  final bool isFolder;
  Uint8List bytes;
  DateTime modifiedUtc;
  Map<String, String> appProperties;

  _MemDriveEntry({
    required this.id,
    required this.parentId,
    required this.name,
    required this.isFolder,
    required this.bytes,
    required this.modifiedUtc,
    required this.appProperties,
  });

  CloudDriveFile toDriveFile() => CloudDriveFile(
        id: id,
        name: name,
        sizeBytes: bytes.length,
        modifiedTimeUtc: modifiedUtc,
        appProperties: Map<String, String>.unmodifiable(appProperties),
        mimeType: isFolder ? kDriveFolderMimeType : 'application/octet-stream',
        parentId: parentId,
      );
}

class FakeGoogleDriveClient implements CloudDriveApi {
  final Map<String, _MemDriveEntry> _entries = <String, _MemDriveEntry>{};
  int _nextId = 1;
  bool offline = false;
  Duration artificialDelay = Duration.zero;
  int uploadCalls = 0;
  int updateCalls = 0;
  int downloadCalls = 0;

  void _checkOnline() {
    if (offline) {
      throw const CloudDriveException(
        'Offline network error',
        isNetworkError: true,
      );
    }
  }

  Future<void> _maybeDelay() async {
    if (artificialDelay > Duration.zero) {
      await Future<void>.delayed(artificialDelay);
    }
  }

  Future<CloudDriveFile> seedRemoteFile({
    required String coreId,
    required String name,
    required List<int> bytes,
    String device = 'other-device',
    DateTime? modifiedUtc,
  }) async {
    final prevOffline = offline;
    final prevDelay = artificialDelay;
    offline = false;
    artificialDelay = Duration.zero;
    try {
      final folderId =
          await ensureFolderPath(<String>['UniversalEmu', 'Saves', coreId]);
      final raw = Uint8List.fromList(bytes);
      final sha = sha256Hex(raw);
      final ts = modifiedUtc ?? DateTime.now().toUtc();
      final existing = _entries.values.where(
        (e) => !e.isFolder && e.parentId == folderId && e.name == name,
      );
      if (existing.isNotEmpty) {
        final entry = existing.first;
        entry.bytes = raw;
        entry.modifiedUtc = ts;
        entry.appProperties = <String, String>{
          'ue_sha256': sha,
          'ue_device': device,
        };
        return entry.toDriveFile();
      }
      final id = 'f_${_nextId++}';
      final created = _MemDriveEntry(
        id: id,
        parentId: folderId,
        name: name,
        isFolder: false,
        bytes: raw,
        modifiedUtc: ts,
        appProperties: <String, String>{
          'ue_sha256': sha,
          'ue_device': device,
        },
      );
      _entries[id] = created;
      return created.toDriveFile();
    } finally {
      offline = prevOffline;
      artificialDelay = prevDelay;
    }
  }

  @override
  Future<String> ensureFolderPath(List<String> segments) async {
    await _maybeDelay();
    _checkOnline();
    var parentId = 'root';
    for (final seg in segments) {
      final found = _entries.values.where(
        (e) => e.isFolder && e.parentId == parentId && e.name == seg,
      );
      if (found.isNotEmpty) {
        parentId = found.first.id;
      } else {
        final id = 'dir_${_nextId++}';
        _entries[id] = _MemDriveEntry(
          id: id,
          parentId: parentId,
          name: seg,
          isFolder: true,
          bytes: Uint8List(0),
          modifiedUtc: DateTime.now().toUtc(),
          appProperties: const <String, String>{},
        );
        parentId = id;
      }
    }
    return parentId;
  }

  @override
  Future<List<CloudDriveFile>> listFiles(String folderId) async {
    await _maybeDelay();
    _checkOnline();
    return _entries.values
        .where((e) => e.parentId == folderId)
        .map((e) => e.toDriveFile())
        .toList(growable: false);
  }

  @override
  Future<Uint8List> downloadFile(String fileId) async {
    await _maybeDelay();
    _checkOnline();
    downloadCalls++;
    final entry = _entries[fileId];
    if (entry == null) {
      throw const CloudDriveException('File not found', statusCode: 404);
    }
    return Uint8List.fromList(entry.bytes);
  }

  @override
  Future<CloudDriveFile> uploadFile({
    required String parentFolderId,
    required String name,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  }) async {
    await _maybeDelay();
    _checkOnline();
    uploadCalls++;
    final id = 'f_${_nextId++}';
    final created = _MemDriveEntry(
      id: id,
      parentId: parentFolderId,
      name: name,
      isFolder: false,
      bytes: Uint8List.fromList(bytes),
      modifiedUtc: DateTime.now().toUtc(),
      appProperties: Map<String, String>.from(appProperties),
    );
    _entries[id] = created;
    return created.toDriveFile();
  }

  @override
  Future<CloudDriveFile> updateFile({
    required String fileId,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  }) async {
    await _maybeDelay();
    _checkOnline();
    updateCalls++;
    final entry = _entries[fileId];
    if (entry == null) {
      throw const CloudDriveException('File not found', statusCode: 404);
    }
    entry.bytes = Uint8List.fromList(bytes);
    entry.modifiedUtc = DateTime.now().toUtc();
    entry.appProperties = Map<String, String>.from(appProperties);
    return entry.toDriveFile();
  }

  @override
  Future<void> deleteFile(String fileId) async {
    await _maybeDelay();
    _checkOnline();
    _entries.remove(fileId);
  }
}

void main() {
  late Directory tempRoot;
  late Directory savesDir;
  late Directory dataDir;
  late FakeGoogleDriveClient drive;
  late CloudSyncService service;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('ue_steam_cloud_hooks_');
    savesDir = Directory('${tempRoot.path}${Platform.pathSeparator}saves')
      ..createSync(recursive: true);
    dataDir = Directory('${tempRoot.path}${Platform.pathSeparator}data')
      ..createSync(recursive: true);
    drive = FakeGoogleDriveClient();
    service = CloudSyncService.forTest(
      api: drive,
      savesDir: savesDir.path,
      dataRootDir: dataDir.path,
    );
    await service.initialize();
  });

  tearDown(() async {
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test(
      'syncBeforeGameLaunch auto-downloads newer remote save with pre-overwrite backup (both core subdir and root saves)',
      () async {
    // 1. Seed initial baseline save in root savesDir (`pokemon_emerald.srm`)
    final localRootSave = File(
      '${savesDir.path}${Platform.pathSeparator}pokemon_emerald.srm',
    );
    await localRootSave.writeAsBytes(<int>[1, 2, 3, 4]);

    final firstUpload = await service.syncAfterGameSaveOrExit(
      coreId: 'mgba',
      gameStem: 'pokemon_emerald',
      debounce: Duration.zero,
    );
    expect(firstUpload.uploaded, 1);

    // 2. Another device updates `_root/pokemon_emerald.srm` on Google Drive
    await drive.seedRemoteFile(
      coreId: CloudSyncService.rootSavesBucket,
      name: 'pokemon_emerald.srm',
      bytes: <int>[9, 9, 9, 9, 9],
      device: 'android-phone',
    );

    // 3. Before launching the game on PC, syncBeforeGameLaunch pulls the newer save
    final preLaunch = await service.syncBeforeGameLaunch(
      coreId: 'mgba',
      gameStem: 'pokemon_emerald',
    );
    expect(preLaunch.timedOut, isFalse);
    expect(preLaunch.hasConflict, isFalse);
    expect(preLaunch.summary.downloaded, 1);
    expect(await localRootSave.readAsBytes(), <int>[9, 9, 9, 9, 9]);

    // Pre-overwrite backup was preserved
    final backupDir = Directory(
      '${savesDir.path}${Platform.pathSeparator}${CloudSyncService.backupsDirName}',
    );
    expect(backupDir.existsSync(), isTrue);
    expect(backupDir.listSync().whereType<File>(), isNotEmpty);

    final status = service.getGameCloudStatus('mgba', 'pokemon_emerald');
    expect(status.state, GameCloudState.synced);
    expect(status.lastModifiedUtc, isNotNull);
  });

  test(
      'syncBeforeGameLaunch enforces short timeout without blocking game launch when network stalls',
      () async {
    drive.artificialDelay = const Duration(milliseconds: 700);
    final sw = Stopwatch()..start();

    final res = await service.syncBeforeGameLaunch(
      coreId: 'citra',
      gameStem: 'omega_ruby',
      timeout: const Duration(milliseconds: 120),
    );
    sw.stop();

    expect(res.timedOut, isTrue);
    expect(res.hasConflict, isFalse);
    expect(sw.elapsedMilliseconds, lessThan(500));

    // Allow background delayed operation to settle before tearDown deletes tempRoot.
    await Future<void>.delayed(const Duration(milliseconds: 800));
  });

  test(
      'syncBeforeGameLaunch surfaces conflict strictly for the target game when both local and remote diverged',
      () async {
    final mgbaDir = Directory('${savesDir.path}${Platform.pathSeparator}mgba')
      ..createSync(recursive: true);
    final targetSave =
        File('${mgbaDir.path}${Platform.pathSeparator}zelda_minish.srm');
    await targetSave.writeAsBytes(<int>[10, 20, 30]);
    await service.syncAfterGameSaveOrExit(
      coreId: 'mgba',
      gameStem: 'zelda_minish',
      debounce: Duration.zero,
    );

    // Local changes AND remote changes independently -> 3-way conflict
    await targetSave.writeAsBytes(<int>[10, 20, 30, 40]);
    await drive.seedRemoteFile(
      coreId: 'mgba',
      name: 'zelda_minish.srm',
      bytes: <int>[99, 88, 77],
      device: 'pixel-9',
    );

    final res = await service.syncBeforeGameLaunch(
      coreId: 'mgba',
      gameStem: 'zelda_minish',
    );
    expect(res.hasConflict, isTrue);
    expect(res.gameConflicts, hasLength(1));
    expect(res.gameConflicts.first.fileName, 'zelda_minish.srm');

    // Another game in the same core is NOT flagged as conflicted
    expect(
      service.getGameCloudStatus('mgba', 'metroid_fusion').state,
      GameCloudState.synced,
    );
    expect(
      service.getGameCloudStatus('mgba', 'zelda_minish').state,
      GameCloudState.conflict,
    );
  });

  test(
      'syncAfterGameSaveOrExit debounces rapid calls and queues offline uploads into pendingOffline state',
      () async {
    final snesDir = Directory('${savesDir.path}${Platform.pathSeparator}snes9x')
      ..createSync(recursive: true);
    final saveFile =
        File('${snesDir.path}${Platform.pathSeparator}chrono_trigger.srm');
    await saveFile.writeAsBytes(<int>[1, 1, 1]);

    // Rapid back-to-back triggers coalesce into 1 upload call
    final f1 = service.syncAfterGameSaveOrExit(
      coreId: 'snes9x',
      gameStem: 'chrono_trigger',
      debounce: const Duration(milliseconds: 60),
    );
    await saveFile.writeAsBytes(<int>[2, 2, 2]);
    final f2 = service.syncAfterGameSaveOrExit(
      coreId: 'snes9x',
      gameStem: 'chrono_trigger',
      debounce: const Duration(milliseconds: 60),
    );

    final summaries = await Future.wait(<Future<CloudSyncSummary>>[f1, f2]);
    expect(summaries.last.uploaded, 1);
    expect(drive.uploadCalls, 1);

    // Go offline and modify save -> queued into pendingUploads
    drive.offline = true;
    await saveFile.writeAsBytes(<int>[3, 3, 3]);
    final offlineRes = await service.syncAfterGameSaveOrExit(
      coreId: 'snes9x',
      gameStem: 'chrono_trigger',
      debounce: Duration.zero,
    );
    expect(offlineRes.queued, 1);
    final pendingStatus =
        service.getGameCloudStatus('snes9x', 'chrono_trigger');
    expect(pendingStatus.state, GameCloudState.pendingOffline);
    expect(pendingStatus.pendingCount, 1);
  });

  test(
      'syncAfterGameSaveOrExit for 3DS (citra) automatically uploads nested Citra/sdmc saves via extraBucketsForCore',
      () async {
    final sep = Platform.pathSeparator;
    final nested3dsSave = File(
      '${savesDir.path}${sep}Citra${sep}sdmc${sep}Nintendo 3DS${sep}0000${sep}0000${sep}title${sep}00040000${sep}00055e00${sep}data${sep}00000001${sep}main',
    );
    await nested3dsSave.parent.create(recursive: true);
    await nested3dsSave.writeAsBytes(<int>[42, 43, 44, 45]);

    final summary = await service.syncAfterGameSaveOrExit(
      coreId: 'citra',
      gameStem: 'pokemon_y',
      debounce: Duration.zero,
    );
    expect(summary.errors, isEmpty);
    expect(summary.uploaded, 1);
    expect(
      service.getGameCloudStatus('citra', 'pokemon_y').state,
      GameCloudState.synced,
    );
  });
}
