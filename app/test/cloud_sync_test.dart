import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/cloud/cloud_sync_manifest.dart';
import 'package:universal_emu/core/cloud/cloud_sync_service.dart';
import 'package:universal_emu/core/cloud/google_drive_auth.dart';
import 'package:universal_emu/core/cloud/google_drive_client.dart';

class _FakeEntry {
  final String id;
  final String parentId;
  final String name;
  final bool isFolder;
  Uint8List bytes;
  DateTime modifiedUtc;
  Map<String, String> appProperties;

  _FakeEntry({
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
  final Map<String, _FakeEntry> _entries = <String, _FakeEntry>{};
  int _nextId = 1;
  bool offline = false;
  Duration artificialDelay = Duration.zero;
  int uploadCalls = 0;
  int updateCalls = 0;
  int downloadCalls = 0;

  void _checkOnline() {
    if (offline) {
      throw const CloudDriveException(
        'Sem conexão com a internet',
        isNetworkError: true,
      );
    }
  }

  Future<void> _maybeDelay() async {
    if (artificialDelay > Duration.zero) {
      await Future<void>.delayed(artificialDelay);
    }
  }

  /// Helper to seed or mutate a remote file as if another device uploaded it.
  Future<CloudDriveFile> seedRemoteFile({
    required String coreId,
    required String name,
    required Uint8List bytes,
    String device = 'other-device',
    DateTime? modifiedUtc,
  }) async {
    final prevOffline = offline;
    offline = false;
    try {
      final folderId =
          await ensureFolderPath(<String>['UniversalEmu', 'Saves', coreId]);
      final existing = _entries.values.where(
        (e) => !e.isFolder && e.parentId == folderId && e.name == name,
      );
      final sha = sha256Hex(bytes);
      final ts = (modifiedUtc ?? DateTime.now().toUtc());
      if (existing.isNotEmpty) {
        final e = existing.first;
        e.bytes = Uint8List.fromList(bytes);
        e.modifiedUtc = ts;
        e.appProperties = <String, String>{
          'ue_sha256': sha,
          'ue_device': device,
        };
        return e.toDriveFile();
      }
      final id = 'file_${_nextId++}';
      final created = _FakeEntry(
        id: id,
        parentId: folderId,
        name: name,
        isFolder: false,
        bytes: Uint8List.fromList(bytes),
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
    }
  }

  Uint8List? getRemoteBytes(String fileId) => _entries[fileId]?.bytes;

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
        final id = 'folder_${_nextId++}';
        _entries[id] = _FakeEntry(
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
        .toList();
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
    final id = 'file_${_nextId++}';
    final entry = _FakeEntry(
      id: id,
      parentId: parentFolderId,
      name: name,
      isFolder: false,
      bytes: Uint8List.fromList(bytes),
      modifiedUtc: DateTime.now().toUtc(),
      appProperties: Map<String, String>.from(appProperties),
    );
    _entries[id] = entry;
    return entry.toDriveFile();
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
  Future<void> deleteFile(String fileId) async {
    await _maybeDelay();
    _checkOnline();
    _entries.remove(fileId);
  }
}

void main() {
  group('SHA-256 & RFC 7636 PKCE', () {
    test('pure-Dart SHA-256 matches NIST test vectors', () {
      expect(
        sha256Hex(const <int>[]),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('computeS256Challenge matches RFC 7636 Appendix B test vector', () {
      const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
      const expectedChallenge = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';
      expect(computeS256Challenge(verifier), expectedChallenge);
    });

    test('generateCodeVerifier and generateState produce valid RFC 7636 tokens', () {
      final verifier = generateCodeVerifier(length: 64);
      expect(verifier.length, 64);
      expect(RegExp(r'^[A-Za-z0-9\-._~]+$').hasMatch(verifier), isTrue);

      final state = generateState();
      expect(state.length, greaterThanOrEqualTo(32));
      expect(state.contains('='), isFalse);
    });
  });

  group('GoogleDriveAuthStore encrypted storage & auto-refresh', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ue_auth_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('persists encrypted credentials, auto-refreshes before expiry, and revokes on disconnect', () async {
      // Write a local cloud_sync_config.json with a dummy client ID.
      await File('${tempDir.path}${Platform.pathSeparator}cloud_sync_config.json')
          .writeAsString(
        jsonEncode(<String, dynamic>{
          'desktopClientId': 'test-desktop-client-id',
          'androidClientId': 'test-android-client-id',
        }),
      );

      var refreshHits = 0;
      var revokeHits = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((HttpRequest req) async {
        final body = await utf8.decodeStream(req);
        if (req.uri.path == '/token') {
          refreshHits++;
          expect(body, contains('grant_type=refresh_token'));
          expect(body, contains('refresh_token=ref_tok_123'));
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(<String, dynamic>{
            'access_token': 'fresh_access_tok_999',
            'expires_in': 3600,
          }));
          await req.response.close();
        } else if (req.uri.path == '/revoke') {
          revokeHits++;
          expect(body, contains('token=ref_tok_123'));
          req.response.statusCode = 200;
          await req.response.close();
        } else {
          req.response.statusCode = 404;
          await req.response.close();
        }
      });

      final store = GoogleDriveAuthStore(
        dataRootDir: tempDir.path,
        protectSecret: (plain) async =>
            'ENC:${base64Encode(utf8.encode(plain))}',
        unprotectSecret: (cipher) async {
          if (!cipher.startsWith('ENC:')) return null;
          return utf8.decode(base64Decode(cipher.substring(4)));
        },
        tokenEndpoint: 'http://127.0.0.1:${server.port}/token',
        revokeEndpoint: 'http://127.0.0.1:${server.port}/revoke',
      );

      // Save an expiring token (30s left < 60s margin).
      await store.save(GoogleDriveTokens(
        accessToken: 'stale_access_tok',
        refreshToken: 'ref_tok_123',
        expiresAtUtc: DateTime.now().toUtc().add(const Duration(seconds: 30)),
        accountEmail: 'player@example.com',
      ));

      final credFile = File(
        '${tempDir.path}${Platform.pathSeparator}${GoogleDriveAuthStore.credentialsFileName}',
      );
      expect(credFile.existsSync(), isTrue);
      expect(await credFile.readAsString(), startsWith('ENC:'));

      // Getting valid access token should trigger auto-refresh.
      final token = await store.getValidAccessToken();
      expect(token, 'fresh_access_tok_999');
      expect(refreshHits, 1);

      // Second call should reuse the newly refreshed token without refreshing again.
      final cachedToken = await store.getValidAccessToken();
      expect(cachedToken, 'fresh_access_tok_999');
      expect(refreshHits, 1);

      // Disconnect should call revoke and delete credentials file.
      await store.disconnect();
      expect(revokeHits, 1);
      expect(credFile.existsSync(), isFalse);
      expect(store.isConnected, isFalse);
    });
  });

  group('CloudSyncService 3-way SHA-256 sync', () {
    late Directory tempRoot;
    late Directory savesDir;
    late Directory dataRootDir;
    late FakeGoogleDriveClient fakeApi;
    late CloudSyncService service;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('ue_cloud_sync_test_');
      savesDir = Directory('${tempRoot.path}${Platform.pathSeparator}saves');
      dataRootDir = Directory('${tempRoot.path}${Platform.pathSeparator}data');
      await savesDir.create(recursive: true);
      await dataRootDir.create(recursive: true);
      fakeApi = FakeGoogleDriveClient();
      service = CloudSyncService.forTest(
        api: fakeApi,
        savesDir: savesDir.path,
        dataRootDir: dataRootDir.path,
        deviceName: 'pc-desktop',
      );
      await service.initialize();
    });

    tearDown(() async {
      if (tempRoot.existsSync()) {
        await tempRoot.delete(recursive: true);
      }
    });

    Future<File> writeLocalSave(String coreId, String fileName, String content) async {
      final dir = Directory('${savesDir.path}${Platform.pathSeparator}$coreId');
      await dir.create(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      await file.writeAsBytes(utf8.encode(content), flush: true);
      return file;
    }

    test('uploads local-only save and no-ops when unchanged', () async {
      await writeLocalSave('snes', 'chrono.srm', 'save-v1');

      final first = await service.syncAll();
      expect(first.uploaded, 1);
      expect(first.downloaded, 0);
      expect(first.conflicts, 0);
      expect(service.syncedFileCount, 1);

      final folderId = await fakeApi.ensureFolderPath(
        const <String>['UniversalEmu', 'Saves', 'snes'],
      );
      final remoteFiles = await fakeApi.listFiles(folderId);
      expect(remoteFiles.length, 1);
      expect(remoteFiles.first.name, 'chrono.srm');
      expect(remoteFiles.first.sha256, sha256Hex(utf8.encode('save-v1')));
      expect(remoteFiles.first.deviceName, 'pc-desktop');

      // Second sync with zero changes -> no-op.
      final uploadsBefore = fakeApi.uploadCalls + fakeApi.updateCalls;
      final downloadsBefore = fakeApi.downloadCalls;
      final second = await service.syncAll();
      expect(second.uploaded, 0);
      expect(second.downloaded, 0);
      expect(second.skipped, 1);
      expect(fakeApi.uploadCalls + fakeApi.updateCalls, uploadsBefore);
      expect(fakeApi.downloadCalls, downloadsBefore);
    });

    test('downloads remote save and creates .cloud_backups/ safety copy before overwrite', () async {
      // Seed remote-only save and sync -> fresh download.
      await fakeApi.seedRemoteFile(
        coreId: 'gba',
        name: 'emerald.sav',
        bytes: Uint8List.fromList(utf8.encode('remote-v1')),
        device: 'android-phone',
      );

      final first = await service.syncAll();
      expect(first.downloaded, 1);
      final localFile = File(
        '${savesDir.path}${Platform.pathSeparator}gba${Platform.pathSeparator}emerald.sav',
      );
      expect(localFile.existsSync(), isTrue);
      expect(await localFile.readAsString(), 'remote-v1');

      // Another device updates the remote save while local stays at v1.
      await fakeApi.seedRemoteFile(
        coreId: 'gba',
        name: 'emerald.sav',
        bytes: Uint8List.fromList(utf8.encode('remote-v2-progress')),
        device: 'android-phone',
      );

      final second = await service.syncAll();
      expect(second.downloaded, 1);
      expect(second.conflicts, 0);
      expect(await localFile.readAsString(), 'remote-v2-progress');

      // Verify pre-overwrite safety copy in saves/.cloud_backups/ has exact v1 bytes!
      final backupDir = Directory(
        '${savesDir.path}${Platform.pathSeparator}${CloudSyncService.backupsDirName}',
      );
      expect(backupDir.existsSync(), isTrue);
      final backups = backupDir.listSync().whereType<File>().toList();
      expect(backups.length, 1);
      expect(await backups.first.readAsString(), 'remote-v1');
    });

    test('detects 3-way conflict and resolves all 3 modes (keepLocal, useRemote, keepBoth)', () async {
      // Baseline v1 synced on both sides.
      final f1 = await writeLocalSave('ps1', 'ff7.mcr', 'base-v1');
      final f2 = await writeLocalSave('ps1', 'mgs.mcr', 'base-v1');
      final f3 = await writeLocalSave('ps1', 'sotn.mcr', 'base-v1');
      expect((await service.syncAll()).uploaded, 3);

      // Diverge all three files on BOTH local and remote.
      await f1.writeAsString('local-ff7-v2', flush: true);
      await fakeApi.seedRemoteFile(
        coreId: 'ps1',
        name: 'ff7.mcr',
        bytes: Uint8List.fromList(utf8.encode('remote-ff7-v2')),
        device: 'pixel-8',
      );

      await f2.writeAsString('local-mgs-v2', flush: true);
      await fakeApi.seedRemoteFile(
        coreId: 'ps1',
        name: 'mgs.mcr',
        bytes: Uint8List.fromList(utf8.encode('remote-mgs-v2')),
        device: 'pixel-8',
      );

      await f3.writeAsString('local-sotn-v2', flush: true);
      await fakeApi.seedRemoteFile(
        coreId: 'ps1',
        name: 'sotn.mcr',
        bytes: Uint8List.fromList(utf8.encode('remote-sotn-v2')),
        device: 'pixel-8',
      );

      final syncRes = await service.syncAll();
      expect(syncRes.conflicts, 3);
      expect(service.conflicts.length, 3);
      // Local files must NOT be overwritten before user resolves conflicts.
      expect(await f1.readAsString(), 'local-ff7-v2');
      expect(await f2.readAsString(), 'local-mgs-v2');
      expect(await f3.readAsString(), 'local-sotn-v2');

      // 1. keepLocal -> uploads local to remote.
      final c1 = service.conflicts.firstWhere((c) => c.fileName == 'ff7.mcr');
      expect(c1.remoteDevice, 'pixel-8');
      await service.resolveConflict(c1, CloudConflictResolution.keepLocal);
      expect(
        utf8.decode(fakeApi.getRemoteBytes(c1.remoteFileId)!),
        'local-ff7-v2',
      );
      expect(await f1.readAsString(), 'local-ff7-v2');

      // 2. useRemote -> backs up local to .cloud_backups/ and writes remote.
      final c2 = service.conflicts.firstWhere((c) => c.fileName == 'mgs.mcr');
      await service.resolveConflict(c2, CloudConflictResolution.useRemote);
      expect(await f2.readAsString(), 'remote-mgs-v2');
      final backupDir = Directory(
        '${savesDir.path}${Platform.pathSeparator}${CloudSyncService.backupsDirName}',
      );
      final backupContents = backupDir
          .listSync()
          .whereType<File>()
          .map((f) => f.readAsStringSync())
          .toList();
      expect(backupContents, contains('local-mgs-v2'));

      // 3. keepBoth -> preserves local as .conflict_<ts> and writes remote to canonical path.
      final c3 = service.conflicts.firstWhere((c) => c.fileName == 'sotn.mcr');
      await service.resolveConflict(c3, CloudConflictResolution.keepBoth);
      expect(await f3.readAsString(), 'remote-sotn-v2');
      final ps1Dir = Directory('${savesDir.path}${Platform.pathSeparator}ps1');
      final conflictCopies = ps1Dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('sotn.conflict_'))
          .toList();
      expect(conflictCopies.length, 1);
      expect(await conflictCopies.first.readAsString(), 'local-sotn-v2');

      expect(service.conflicts, isEmpty);
    });

    test('queues offline post-session saves and flushes on reconnect', () async {
      await writeLocalSave('n64', 'oot.eep', 'offline-progress');
      fakeApi.offline = true;

      final offlineRes = await service.syncAfterSession('n64');
      expect(offlineRes.hasErrors, isTrue);
      expect(offlineRes.queued, 1);
      expect(service.pendingUploads, contains('n64/oot.eep'));

      // Reconnect and flush.
      fakeApi.offline = false;
      final flushRes = await service.syncAll();
      expect(flushRes.hasErrors, isFalse);
      expect(flushRes.uploaded, 1);
      expect(service.pendingUploads, isEmpty);
    });

    test('respects includeSaveStates toggle and quickSyncBeforeLaunch timeout', () async {
      await writeLocalSave('snes', 'mario.state0', 'state-bytes');

      // Disabled by default -> skipped.
      expect((await service.syncAll()).uploaded, 0);

      // Enable save states -> uploaded.
      await service.setIncludeSaveStates(true);
      expect((await service.syncAll()).uploaded, 1);

      // Slow remote should not hang quickSyncBeforeLaunch past timeout.
      fakeApi.artificialDelay = const Duration(milliseconds: 500);
      final sw = Stopwatch()..start();
      final quick = await service.quickSyncBeforeLaunch(
        'snes',
        timeout: const Duration(milliseconds: 120),
      );
      sw.stop();
      expect(quick.hasErrors, isTrue);
      expect(sw.elapsedMilliseconds, lessThan(450));
    });
  });

  group('GoogleDriveClient HTTP 429/503 exponential backoff retry', () {
    test('retries HTTP 429 and 503 with exponential backoff and succeeds', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var attempts = 0;
      server.listen((HttpRequest req) async {
        attempts++;
        if (attempts == 1) {
          req.response.statusCode = 429;
          req.response.write('rate limited');
          await req.response.close();
          return;
        }
        if (attempts == 2) {
          req.response.statusCode = 503;
          req.response.write('service unavailable');
          await req.response.close();
          return;
        }
        req.response.statusCode = 200;
        req.response.add(utf8.encode('recovered-save-data'));
        await req.response.close();
      });

      final recordedDelays = <Duration>[];
      final client = GoogleDriveClient(
        accessTokenProvider: () async => 'test-token',
        apiBaseUrl: 'http://127.0.0.1:${server.port}',
        uploadBaseUrl: 'http://127.0.0.1:${server.port}',
        maxRetries: 4,
        initialBackoff: const Duration(milliseconds: 100),
        delayFn: (d) async => recordedDelays.add(d),
      );

      final bytes = await client.downloadFile('file_xyz');
      expect(utf8.decode(bytes), 'recovered-save-data');
      expect(attempts, 3);
      expect(recordedDelays, const <Duration>[
        Duration(milliseconds: 100),
        Duration(milliseconds: 200),
      ]);
    });
  });

  group('GoogleDriveOAuthConfig & Onboarding Drive step', () {
    test('parses Google Cloud installed JSON and roundtrips save/load', () async {
      final parsed = GoogleDriveOAuthConfig.parseCredentialsJson('''
      {
        "installed": {
          "client_id": "123456-abc.apps.googleusercontent.com",
          "client_secret": "GOCSPX-test-secret"
        }
      }
      ''');
      expect(parsed, isNotNull);
      expect(parsed!.clientId, '123456-abc.apps.googleusercontent.com');
      expect(parsed.clientSecret, 'GOCSPX-test-secret');

      final tmp = await Directory.systemTemp.createTemp('ue_oauth_cfg_');
      addTearDown(() async {
        if (tmp.existsSync()) await tmp.delete(recursive: true);
      });

      await GoogleDriveOAuthConfig.save(
        tmp.path,
        desktopClientId: parsed.clientId,
        desktopClientSecret: parsed.clientSecret,
        androidClientId: '987654-android.apps.googleusercontent.com',
      );

      final loaded = await GoogleDriveOAuthConfig.load(tmp.path);
      expect(loaded.desktopClientId, '123456-abc.apps.googleusercontent.com');
      expect(loaded.desktopClientSecret, 'GOCSPX-test-secret');
      expect(loaded.androidClientId, '987654-android.apps.googleusercontent.com');
    });

    test('androidOAuthRedirectUriForClientId builds RFC 3986 reversed scheme without underscores',
        () {
      const clientId =
          '474980861289-5cda376cuqpf1hplc0dbh6sknom5gboe.apps.googleusercontent.com';
      final uri = androidOAuthRedirectUriForClientId(clientId);
      expect(
        uri,
        'com.googleusercontent.apps.474980861289-5cda376cuqpf1hplc0dbh6sknom5gboe:/oauth2redirect',
      );
      expect(uri.contains('_'), isFalse);

      expect(
        () => androidOAuthRedirectUriForClientId('invalid_client_id'),
        throwsA(isA<GoogleDriveAuthException>()),
      );
      expect(
        () => androidOAuthRedirectUriForClientId(
          'bad_prefix.apps.googleusercontent.com',
        ),
        throwsA(isA<GoogleDriveAuthException>()),
      );
    });
  });
}
