import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../bridge/native_bridge.dart';
import 'cloud_save_scanner.dart';
import 'cloud_sync_manifest.dart';
import 'cloud_sync_models.dart';
import 'google_drive_auth.dart';
import 'google_drive_client.dart';

export 'cloud_sync_models.dart';

part 'cloud_sync_hooks.dart';

/// Orchestrates Google Drive cloud save synchronization using 3-way SHA-256 merge,
/// pre-overwrite backups in `saves/.cloud_backups/`, and offline upload queueing.
class CloudSyncService extends ChangeNotifier {
  static const Set<String> batterySaveExtensions =
      CloudSaveScanner.batterySaveExtensions;

  static const String backupsDirName = '.cloud_backups';
  static const String rootSavesBucket = '_root';
  static const int _maxEventLogSize = 20;
  static const String _sessionExpiredMessage =
      'Sessão do Google Drive expirada. Conecte novamente sua conta Google para sincronizar.';

  static final CloudSyncService instance = CloudSyncService._singleton();

  final String? _savesDirOverride;
  final String? _dataRootDirOverride;
  final String Function()? _savesDirProvider;
  final String Function()? _dataRootDirProvider;
  final String _deviceName;
  final GoogleDriveAuthStore? _authStore;
  late final CloudDriveApi _api;

  CloudSyncManifest _manifest = CloudSyncManifest();
  bool _initialized = false;
  bool _isSyncing = false;
  bool _isConnected;
  String? _accountEmail;
  String? _lastError;
  final List<CloudSyncConflict> _conflicts = <CloudSyncConflict>[];
  final List<CloudSyncEvent> _recentEvents = <CloudSyncEvent>[];
  final Map<String, Timer> _debounceTimers = <String, Timer>{};
  final Map<String, Completer<CloudSyncSummary>> _debounceCompleters =
      <String, Completer<CloudSyncSummary>>{};

  CloudSyncService._singleton()
      : _savesDirOverride = null,
        _dataRootDirOverride = null,
        _savesDirProvider = null,
        _dataRootDirProvider = null,
        _deviceName = _defaultDeviceName(),
        _isConnected = false,
        _authStore = GoogleDriveAuthStore(
          dataRootDirProvider: () => NativeBridge.instance.dataRootDir,
        ) {
    _api = GoogleDriveClient(
      accessTokenProvider: _authStore!.getValidAccessToken,
      onUnauthorizedRefresh: _authStore.forceRefreshAccessToken,
    );
  }

  /// Testable constructor allowing injection of a fake [CloudDriveApi],
  /// optional [GoogleDriveAuthStore], and isolated temp directories.
  CloudSyncService.forTest({
    required CloudDriveApi api,
    String? savesDir,
    String? dataRootDir,
    String Function()? savesDirProvider,
    String Function()? dataRootDirProvider,
    GoogleDriveAuthStore? authStore,
    String deviceName = 'test-device',
    bool isConnected = true,
    String? accountEmail = 'tester@example.com',
  })  : assert(
          savesDir != null || savesDirProvider != null,
          'Either savesDir or savesDirProvider must be supplied.',
        ),
        assert(
          dataRootDir != null || dataRootDirProvider != null,
          'Either dataRootDir or dataRootDirProvider must be supplied.',
        ),
        _savesDirOverride = savesDir,
        _dataRootDirOverride = dataRootDir,
        _savesDirProvider = savesDirProvider,
        _dataRootDirProvider = dataRootDirProvider,
        _deviceName = deviceName,
        _authStore = authStore,
        _isConnected = isConnected,
        _accountEmail = accountEmail {
    _api = api;
  }

  String get _savesDir => _savesDirProvider != null
      ? _savesDirProvider()
      : (_savesDirOverride ?? NativeBridge.instance.savesDir);

  String get _dataRootDir => _dataRootDirProvider != null
      ? _dataRootDirProvider()
      : (_dataRootDirOverride ?? NativeBridge.instance.dataRootDir);

  static String _defaultDeviceName() {
    try {
      final host = Platform.localHostname.trim();
      if (host.isNotEmpty) return host;
    } catch (_) {}
    return Platform.operatingSystem;
  }

  // --- Public state getters for UI & callers ---

  bool get isInitialized => _initialized;
  bool get isConnected => _isConnected;
  String? get accountEmail => _accountEmail;
  bool get isSyncing => _isSyncing;
  bool get autoSync => _manifest.autoSync;
  bool get includeSaveStates => _manifest.includeSaveStates;
  int get maxSaveStateBytes => _manifest.maxSaveStateBytes;
  int get syncedFileCount => _manifest.totalSyncedFiles;
  int get syncedTotalBytes => _manifest.totalSyncedBytes;
  DateTime? get lastSyncUtc => _manifest.lastSyncUtc;
  String? get lastError => _lastError;
  List<CloudSyncConflict> get conflicts =>
      List<CloudSyncConflict>.unmodifiable(_conflicts);
  List<CloudSyncEvent> get recentEvents =>
      List<CloudSyncEvent>.unmodifiable(_recentEvents);
  Set<String> get pendingUploads =>
      Set<String>.unmodifiable(_manifest.pendingUploads);

  String get configFilePath =>
      GoogleDriveOAuthConfig.configFile(_dataRootDir).path;

  Future<GoogleDriveOAuthConfig> loadOAuthConfig() =>
      GoogleDriveOAuthConfig.load(_dataRootDir);

  Future<bool> hasOAuthClientId() async {
    if (_authStore == null) return true;
    final config = await GoogleDriveOAuthConfig.load(_dataRootDir);
    return config.hasCurrentPlatformClientId;
  }

  Future<void> saveOAuthConfig({
    String? desktopClientId,
    String? desktopClientSecret,
    String? androidClientId,
  }) async {
    await GoogleDriveOAuthConfig.save(
      _dataRootDir,
      desktopClientId: desktopClientId,
      desktopClientSecret: desktopClientSecret,
      androidClientId: androidClientId,
    );
    _lastError = null;
    notifyListeners();
  }

  /// Loads persisted manifest and encrypted OAuth credentials (if present),
  /// ensuring Android platform storage is resolved before inspecting files and
  /// validating expiring OAuth tokens upfront.
  Future<void> initialize() async {
    if (_savesDirOverride == null && _savesDirProvider == null) {
      await NativeBridge.instance.initPlatformStorage();
      await _migrateLegacyTempFilesIfNeeded();
    }
    _manifest = await CloudSyncManifest.load(_dataRootDir);
    final store = _authStore;
    if (store != null) {
      final tokens = await store.load();
      if (tokens == null) {
        _isConnected = false;
        _accountEmail = null;
      } else {
        _isConnected = true;
        _accountEmail = tokens.accountEmail;
        if (tokens.isExpiringWithin(GoogleDriveAuthStore.refreshMargin)) {
          try {
            await store.getValidAccessToken();
            _accountEmail = store.accountEmail ?? _accountEmail;
          } catch (e) {
            if (_isPermanentAuthError(e)) {
              await _markSessionExpired(e, notify: false);
            }
            // Ignore transient SocketException/TimeoutException so offline mode works.
          }
        }
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> _migrateLegacyTempFilesIfNeeded() async {
    if (!Platform.isAndroid) return;
    try {
      final legacyRoot =
          '${Directory.systemTemp.path}${Platform.pathSeparator}UniversalEmu';
      final realRoot = _dataRootDir;
      if (legacyRoot == realRoot) return;
      for (final name in <String>[
        GoogleDriveAuthStore.credentialsFileName,
        CloudSyncManifest.fileName,
        GoogleDriveOAuthConfig.configFileName,
      ]) {
        final legacyFile = File('$legacyRoot${Platform.pathSeparator}$name');
        final realFile = File('$realRoot${Platform.pathSeparator}$name');
        if (legacyFile.existsSync() && !realFile.existsSync()) {
          await realFile.parent.create(recursive: true);
          await legacyFile.copy(realFile.path);
          try {
            await legacyFile.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// Starts interactive OAuth2 authentication with Google Drive and triggers
  /// an immediate background sync when `autoSync` is enabled.
  Future<bool> connect() async {
    final store = _authStore;
    if (store == null) {
      _isConnected = true;
      notifyListeners();
      if (_manifest.autoSync && !_isSyncing) {
        unawaited(syncAll().catchError((_) => const CloudSyncSummary()));
      }
      return true;
    }
    if (!_initialized) {
      await initialize();
    }
    _lastError = null;
    notifyListeners();
    try {
      final tokens = await store.authenticate();
      _isConnected = true;
      _accountEmail = tokens.accountEmail;
      _recordEvent(
        'Conectado ao Google Drive${tokens.accountEmail != null ? ' (${tokens.accountEmail})' : ''}.',
      );
      notifyListeners();
      if (_manifest.autoSync && !_isSyncing) {
        unawaited(syncAll().catchError((_) => const CloudSyncSummary()));
      }
      return true;
    } catch (e) {
      _lastError = e.toString();
      _recordEvent('Falha ao conectar: $e', isError: true);
      notifyListeners();
      return false;
    }
  }

  /// Revokes OAuth2 tokens and deletes local encrypted credentials.
  Future<void> disconnect() async {
    final store = _authStore;
    if (store != null) {
      await store.disconnect();
    }
    _isConnected = false;
    _accountEmail = null;
    _conflicts.clear();
    _lastError = null;
    _recordEvent('Conta Google Drive desconectada.');
    notifyListeners();
  }

  Future<void> setAutoSync(bool enabled) async {
    if (!_initialized) await initialize();
    if (_manifest.autoSync == enabled) return;
    _manifest.autoSync = enabled;
    await _manifest.save(_dataRootDir);
    notifyListeners();
  }

  Future<void> setIncludeSaveStates(bool enabled) async {
    if (!_initialized) await initialize();
    if (_manifest.includeSaveStates == enabled) return;
    _manifest.includeSaveStates = enabled;
    await _manifest.save(_dataRootDir);
    notifyListeners();
  }

  /// Returns whether a file name/subpath + size is eligible for cloud sync.
  bool isEligibleFile(
    String fileName,
    int sizeBytes, {
    String bucket = rootSavesBucket,
    bool allowZeroSizeMetadata = false,
  }) {
    return CloudSaveScanner.isEligibleSave(
      bucket: bucket,
      subPath: fileName,
      sizeBytes: sizeBytes,
      includeSaveStates: _manifest.includeSaveStates,
      maxSaveStateBytes: _manifest.maxSaveStateBytes,
      allowZeroSizeMetadata: allowZeroSizeMetadata,
    );
  }

  /// Fast pre-launch sync for [coreId] bounded by [timeout] (default 4s).
  Future<CloudSyncSummary> quickSyncBeforeLaunch(
    String coreId, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    if (!_initialized) await initialize();
    if (!_isConnected || !_manifest.autoSync) {
      return const CloudSyncSummary();
    }
    try {
      return await _syncCoreInternal(coreId, queueOnFailure: false)
          .timeout(timeout);
    } on TimeoutException {
      _recordEvent(
        'Sync rápido de $coreId expirou após ${timeout.inSeconds}s; iniciando jogo localmente.',
      );
      notifyListeners();
      return const CloudSyncSummary(
        errors: <String>['Timeout no sync pré-lançamento'],
      );
    } catch (e) {
      if (_isPermanentAuthError(e)) {
        await _markSessionExpired(e);
      } else {
        _recordEvent('Sync pré-lançamento ($coreId) ignorado: $e', isError: true);
        notifyListeners();
      }
      return CloudSyncSummary(errors: <String>[e.toString()]);
    }
  }

  /// Post-session sync for [coreId]. When offline or on transient cloud error,
  /// queues changed/local files into [pendingUploads] for later flush.
  Future<CloudSyncSummary> syncAfterSession(String coreId) async {
    if (!_initialized) await initialize();
    if (!_isConnected) {
      return const CloudSyncSummary();
    }
    return _runExclusive(() => _syncCoreInternal(coreId, queueOnFailure: true));
  }

  /// Synchronizes all local and remote buckets and flushes queued offline uploads.
  Future<CloudSyncSummary> syncAll() async {
    if (!_initialized) await initialize();
    if (!_isConnected) {
      return CloudSyncSummary(
        errors: <String>[_lastError ?? 'Google Drive não conectado.'],
      );
    }

    return _runExclusive(() async {
      var uploaded = 0;
      var downloaded = 0;
      var conflicts = 0;
      var skipped = 0;
      var queued = 0;
      final errors = <String>[];

      final coreIdsByLower = <String, String>{};

      // 1. Local directories (and direct root save files) inside savesDir.
      // Note: Linux/Android ext4/f2fs is case-sensitive (`citra` != `Citra`),
      // whereas Windows NTFS is case-insensitive (`citra` == `Citra`).
      final caseSensitiveFs = !Platform.isWindows && !Platform.isMacOS;
      String bucketKey(String name) =>
          caseSensitiveFs ? name : name.toLowerCase();

      void addCaseAwareBucket(String name) {
        final trimmed = name.trim();
        if (trimmed.isEmpty ||
            trimmed.startsWith('.') ||
            trimmed == backupsDirName ||
            trimmed.toLowerCase() == 'cheats') {
          return;
        }
        coreIdsByLower.putIfAbsent(bucketKey(trimmed), () => trimmed);
      }

      final savesRoot = Directory(_savesDir);
      if (savesRoot.existsSync()) {
        var hasRootEligibleFile = false;
        await for (final entity in savesRoot.list(followLinks: false)) {
          if (entity is Directory) {
            addCaseAwareBucket(_baseName(entity.path));
          } else if (entity is File && !hasRootEligibleFile) {
            final name = _baseName(entity.path);
            final stat = await entity.stat();
            if (isEligibleFile(name, stat.size)) {
              hasRootEligibleFile = true;
            }
          }
        }
        if (hasRootEligibleFile) {
          addCaseAwareBucket(rootSavesBucket);
        }
      }

      // 2. Buckets referenced in pendingUploads.
      for (final rel in _manifest.pendingUploads) {
        final slash = rel.indexOf('/');
        if (slash > 0) {
          addCaseAwareBucket(rel.substring(0, slash));
        }
      }

      // 3. Remote directories inside UniversalEmu/Saves/.
      try {
        final remoteSavesFolderId =
            await _api.ensureFolderPath(const <String>['UniversalEmu', 'Saves']);
        final remoteChildren = await _api.listFiles(remoteSavesFolderId);
        for (final child in remoteChildren) {
          if (child.isFolder) {
            addCaseAwareBucket(child.name);
          }
        }
      } catch (e) {
        if (_isPermanentAuthError(e)) {
          await _markSessionExpired(e, notify: false);
          queued += await _queueAllLocalChangedFiles(coreIdsByLower.values.toSet());
          await _manifest.save(_dataRootDir);
          return CloudSyncSummary(
            queued: queued,
            errors: <String>[_sessionExpiredMessage],
          );
        }
        errors.add(e.toString());
        _lastError = e.toString();
        _recordEvent('Erro ao listar pastas remotas: $e', isError: true);
        queued += await _queueAllLocalChangedFiles(coreIdsByLower.values.toSet());
        await _manifest.save(_dataRootDir);
        return CloudSyncSummary(
          queued: queued,
          errors: errors,
        );
      }

      final sortedCores = coreIdsByLower.values.toList()..sort();
      for (final coreId in sortedCores) {
        if (!_isConnected) break;
        final res = await _syncCoreInternal(coreId, queueOnFailure: true);
        uploaded += res.uploaded;
        downloaded += res.downloaded;
        conflicts += res.conflicts;
        skipped += res.skipped;
        queued += res.queued;
        errors.addAll(res.errors);
      }

      if (errors.isEmpty) {
        _manifest.lastSyncUtc = DateTime.now().toUtc();
        _lastError = null;
        _recordEvent(
          'Sincronização concluída: $uploaded enviado(s), $downloaded baixado(s)'
          '${conflicts > 0 ? ', $conflicts conflito(s)' : ''}.',
        );
      } else {
        _lastError = errors.first;
      }

      await _manifest.save(_dataRootDir);
      return CloudSyncSummary(
        uploaded: uploaded,
        downloaded: downloaded,
        conflicts: conflicts,
        skipped: skipped,
        queued: queued,
        errors: errors,
      );
    });
  }

  /// Resolves a previously emitted [CloudSyncConflict] using [resolution].
  Future<void> resolveConflict(
    CloudSyncConflict conflict,
    CloudConflictResolution resolution,
  ) async {
    if (!_initialized) await initialize();
    await _runExclusive(() async {
      final localFile = File(conflict.localFilePath);

      switch (resolution) {
        case CloudConflictResolution.keepLocal:
          final bytes = await localFile.readAsBytes();
          final sha = sha256Hex(bytes);
          final updated = await _api.updateFile(
            fileId: conflict.remoteFileId,
            bytes: bytes,
            appProperties: <String, String>{
              'ue_sha256': sha,
              'ue_device': CloudSaveScanner.safeDeviceProperty(_deviceName),
            },
          );
          final stat = await localFile.stat();
          _manifest.entries[conflict.relativePath] = CloudSyncManifestEntry(
            relativePath: conflict.relativePath,
            sha256: sha,
            sizeBytes: bytes.length,
            localModifiedUtc: stat.modified.toUtc(),
            remoteFileId: updated.id,
            remoteModifiedUtc: updated.modifiedTimeUtc,
            lastSyncedSha256: sha,
          );
          _manifest.pendingUploads.remove(conflict.relativePath);
          _recordEvent('Conflito resolvido (local mantido): ${conflict.relativePath}');

        case CloudConflictResolution.useRemote:
          if (localFile.existsSync()) {
            await _backupBeforeOverwrite(localFile, conflict.relativePath);
          }
          final remoteBytes = await _api.downloadFile(conflict.remoteFileId);
          await _writeFileAtomically(localFile, remoteBytes);
          final remoteSha = sha256Hex(remoteBytes);
          final stat = await localFile.stat();
          _manifest.entries[conflict.relativePath] = CloudSyncManifestEntry(
            relativePath: conflict.relativePath,
            sha256: remoteSha,
            sizeBytes: remoteBytes.length,
            localModifiedUtc: stat.modified.toUtc(),
            remoteFileId: conflict.remoteFileId,
            remoteModifiedUtc: conflict.remoteModifiedUtc,
            lastSyncedSha256: remoteSha,
          );
          _manifest.pendingUploads.remove(conflict.relativePath);
          _recordEvent('Conflito resolvido (remoto usado): ${conflict.relativePath}');

        case CloudConflictResolution.keepBoth:
          if (localFile.existsSync()) {
            final preservedPath = _buildConflictCopyPath(localFile.path);
            await localFile.copy(preservedPath);
          }
          final remoteBytes = await _api.downloadFile(conflict.remoteFileId);
          await _writeFileAtomically(localFile, remoteBytes);
          final remoteSha = sha256Hex(remoteBytes);
          final stat = await localFile.stat();
          _manifest.entries[conflict.relativePath] = CloudSyncManifestEntry(
            relativePath: conflict.relativePath,
            sha256: remoteSha,
            sizeBytes: remoteBytes.length,
            localModifiedUtc: stat.modified.toUtc(),
            remoteFileId: conflict.remoteFileId,
            remoteModifiedUtc: conflict.remoteModifiedUtc,
            lastSyncedSha256: remoteSha,
          );
          _manifest.pendingUploads.remove(conflict.relativePath);
          _recordEvent(
            'Conflito resolvido (ambos mantidos): ${conflict.relativePath}',
          );
      }

      _conflicts.removeWhere((c) => c.relativePath == conflict.relativePath);
      _manifest.lastSyncUtc = DateTime.now().toUtc();
      await _manifest.save(_dataRootDir);
    });
  }

  // --- Internal 3-way SHA-256 merge engine ---

  Future<CloudSyncSummary> _syncCoreInternal(
    String coreId, {
    required bool queueOnFailure,
  }) async {
    var uploaded = 0;
    var downloaded = 0;
    var conflicts = 0;
    var skipped = 0;
    var queued = 0;
    final errors = <String>[];

    final coreDir = _coreDirectoryFor(coreId);
    final localFiles = await CloudSaveScanner.scanBucket(
      bucketDir: coreDir,
      bucket: coreId,
      isRootBucket: coreId == rootSavesBucket,
      includeSaveStates: _manifest.includeSaveStates,
      maxSaveStateBytes: _manifest.maxSaveStateBytes,
    );

    String remoteFolderId;
    final remoteBySubPath = <String, CloudDriveFile>{};
    try {
      remoteFolderId = await _api.ensureFolderPath(
        <String>['UniversalEmu', 'Saves', coreId],
      );
      final remoteList = await _api.listFiles(remoteFolderId);
      for (final f in remoteList) {
        if (f.isFolder) continue;
        final subPath = CloudSaveScanner.decodeRemoteName(f.name);
        if (subPath == null) continue;
        if (isEligibleFile(
          subPath,
          f.sizeBytes,
          bucket: coreId,
          allowZeroSizeMetadata: true,
        )) {
          remoteBySubPath[subPath] = f;
        }
      }
    } catch (e) {
      if (_isPermanentAuthError(e)) {
        await _markSessionExpired(e, notify: false);
        if (queueOnFailure) {
          queued += _queueChangedLocalFilesForCore(localFiles, bucket: coreId);
          await _manifest.save(_dataRootDir);
        }
        return CloudSyncSummary(
          queued: queued,
          errors: <String>[_sessionExpiredMessage],
        );
      }
      errors.add(e.toString());
      _lastError = e.toString();
      if (queueOnFailure) {
        queued += _queueChangedLocalFilesForCore(localFiles, bucket: coreId);
        await _manifest.save(_dataRootDir);
        _recordEvent(
          'Offline ao sincronizar $coreId; $queued arquivo(s) na fila.',
          isError: true,
        );
      }
      return CloudSyncSummary(queued: queued, errors: errors);
    }

    final allSubPaths = <String>{
      ...localFiles.keys,
      ...remoteBySubPath.keys,
    }.toList()
      ..sort();

    final safeDevice = CloudSaveScanner.safeDeviceProperty(_deviceName);

    for (final subPath in allSubPaths) {
      final relPath = '$coreId/$subPath';
      final local = localFiles[subPath];
      final remote = remoteBySubPath[subPath];
      final manifestEntry = _manifest.entries[relPath];
      final lastSyncedSha = manifestEntry?.lastSyncedSha256;

      try {
        if (local != null && remote == null) {
          final created = await _api.uploadFile(
            parentFolderId: remoteFolderId,
            name: local.remoteName,
            bytes: local.bytes,
            appProperties: <String, String>{
              'ue_sha256': local.sha256,
              'ue_device': safeDevice,
            },
          );
          _manifest.entries[relPath] = CloudSyncManifestEntry(
            relativePath: relPath,
            sha256: local.sha256,
            sizeBytes: local.bytes.length,
            localModifiedUtc: local.modifiedUtc,
            remoteFileId: created.id,
            remoteModifiedUtc: created.modifiedTimeUtc,
            lastSyncedSha256: local.sha256,
          );
          _manifest.pendingUploads.remove(relPath);
          _conflicts.removeWhere((c) => c.relativePath == relPath);
          uploaded++;
        } else if (local == null && remote != null) {
          final targetFile = File(
            '${coreDir.path}${Platform.pathSeparator}${subPath.replaceAll('/', Platform.pathSeparator)}',
          );
          if (targetFile.existsSync()) {
            await _backupBeforeOverwrite(targetFile, relPath);
          }
          final remoteBytes = await _api.downloadFile(remote.id);
          await _writeFileAtomically(targetFile, remoteBytes);
          final remoteSha = remote.sha256 ?? sha256Hex(remoteBytes);
          final stat = await targetFile.stat();
          _manifest.entries[relPath] = CloudSyncManifestEntry(
            relativePath: relPath,
            sha256: remoteSha,
            sizeBytes: remoteBytes.length,
            localModifiedUtc: stat.modified.toUtc(),
            remoteFileId: remote.id,
            remoteModifiedUtc: remote.modifiedTimeUtc,
            lastSyncedSha256: remoteSha,
          );
          _manifest.pendingUploads.remove(relPath);
          _conflicts.removeWhere((c) => c.relativePath == relPath);
          downloaded++;
        } else if (local != null && remote != null) {
          final remoteSha = remote.sha256 ??
              sha256Hex(await _api.downloadFile(remote.id));

          if (local.sha256 == remoteSha) {
            _manifest.entries[relPath] = CloudSyncManifestEntry(
              relativePath: relPath,
              sha256: local.sha256,
              sizeBytes: local.bytes.length,
              localModifiedUtc: local.modifiedUtc,
              remoteFileId: remote.id,
              remoteModifiedUtc: remote.modifiedTimeUtc,
              lastSyncedSha256: local.sha256,
            );
            _manifest.pendingUploads.remove(relPath);
            _conflicts.removeWhere((c) => c.relativePath == relPath);
            skipped++;
          } else if (lastSyncedSha != null && local.sha256 == lastSyncedSha) {
            await _backupBeforeOverwrite(local.file, relPath);
            final remoteBytes = await _api.downloadFile(remote.id);
            await _writeFileAtomically(local.file, remoteBytes);
            final downloadedSha = sha256Hex(remoteBytes);
            final stat = await local.file.stat();
            _manifest.entries[relPath] = CloudSyncManifestEntry(
              relativePath: relPath,
              sha256: downloadedSha,
              sizeBytes: remoteBytes.length,
              localModifiedUtc: stat.modified.toUtc(),
              remoteFileId: remote.id,
              remoteModifiedUtc: remote.modifiedTimeUtc,
              lastSyncedSha256: downloadedSha,
            );
            _manifest.pendingUploads.remove(relPath);
            _conflicts.removeWhere((c) => c.relativePath == relPath);
            downloaded++;
          } else if (lastSyncedSha != null && remoteSha == lastSyncedSha) {
            final updated = await _api.updateFile(
              fileId: remote.id,
              bytes: local.bytes,
              appProperties: <String, String>{
                'ue_sha256': local.sha256,
                'ue_device': safeDevice,
              },
            );
            _manifest.entries[relPath] = CloudSyncManifestEntry(
              relativePath: relPath,
              sha256: local.sha256,
              sizeBytes: local.bytes.length,
              localModifiedUtc: local.modifiedUtc,
              remoteFileId: updated.id,
              remoteModifiedUtc: updated.modifiedTimeUtc,
              lastSyncedSha256: local.sha256,
            );
            _manifest.pendingUploads.remove(relPath);
            _conflicts.removeWhere((c) => c.relativePath == relPath);
            uploaded++;
          } else {
            final conflict = CloudSyncConflict(
              relativePath: relPath,
              coreId: coreId,
              fileName: subPath,
              localFilePath: local.file.path,
              localSha256: local.sha256,
              localSizeBytes: local.bytes.length,
              localModifiedUtc: local.modifiedUtc,
              remoteFileId: remote.id,
              remoteSha256: remoteSha,
              remoteSizeBytes: remote.sizeBytes,
              remoteModifiedUtc: remote.modifiedTimeUtc,
              remoteDevice: remote.deviceName,
            );
            _upsertConflict(conflict);
            conflicts++;
          }
        }
      } catch (e) {
        if (_isPermanentAuthError(e)) {
          await _markSessionExpired(e, notify: false);
          errors.add(_sessionExpiredMessage);
          if (queueOnFailure && local != null) {
            _manifest.pendingUploads.add(relPath);
            queued++;
          }
          break;
        }
        errors.add('$relPath: $e');
        if (queueOnFailure && local != null) {
          _manifest.pendingUploads.add(relPath);
          queued++;
        }
      }
    }

    if (errors.isEmpty) {
      _manifest.lastSyncUtc = DateTime.now().toUtc();
    }
    await _manifest.save(_dataRootDir);
    return CloudSyncSummary(
      uploaded: uploaded,
      downloaded: downloaded,
      conflicts: conflicts,
      skipped: skipped,
      queued: queued,
      errors: errors,
    );
  }

  bool _isPermanentAuthError(Object error) {
    if (error is GoogleDriveAuthException && error.isSessionExpired) {
      return true;
    }
    if (error is CloudDriveException && error.statusCode == 401) {
      return true;
    }
    final lower = error.toString().toLowerCase();
    return lower.contains('invalid_grant') ||
        lower.contains('expired or revoked') ||
        lower.contains('resolution_required');
  }

  Future<void> _markSessionExpired(Object error, {bool notify = true}) async {
    await _authStore?.clearExpiredCredentials();
    _isConnected = false;
    _accountEmail = null;
    _lastError = _sessionExpiredMessage;
    _recordEvent('$_sessionExpiredMessage ($error)', isError: true);
    if (notify) {
      notifyListeners();
    }
  }

  Directory _coreDirectoryFor(String coreId) => coreId == rootSavesBucket
      ? Directory(_savesDir)
      : Directory('$_savesDir${Platform.pathSeparator}$coreId');

  int _queueChangedLocalFilesForCore(
    Map<String, LocalSaveCandidate> localFiles, {
    required String bucket,
  }) {
    var count = 0;
    for (final local in localFiles.values) {
      final relPath = '$bucket/${local.subPath}';
      final entry = _manifest.entries[relPath];
      if (entry == null || entry.lastSyncedSha256 != local.sha256) {
        if (_manifest.pendingUploads.add(relPath)) {
          count++;
        }
      }
    }
    return count;
  }

  Future<int> _queueAllLocalChangedFiles(Set<String> coreIds) async {
    var count = 0;
    for (final coreId in coreIds) {
      final coreDir = _coreDirectoryFor(coreId);
      final locals = await CloudSaveScanner.scanBucket(
        bucketDir: coreDir,
        bucket: coreId,
        isRootBucket: coreId == rootSavesBucket,
        includeSaveStates: _manifest.includeSaveStates,
        maxSaveStateBytes: _manifest.maxSaveStateBytes,
      );
      count += _queueChangedLocalFilesForCore(locals, bucket: coreId);
    }
    return count;
  }

  Future<File> _backupBeforeOverwrite(File localFile, String relPath) async {
    final backupDir = Directory(
      '$_savesDir${Platform.pathSeparator}$backupsDirName',
    );
    if (!backupDir.existsSync()) {
      await backupDir.create(recursive: true);
    }
    final safeRel = relPath.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final ts = DateTime.now().toUtc().microsecondsSinceEpoch;
    final backupFile = File(
      '${backupDir.path}${Platform.pathSeparator}${ts}_$safeRel.bak',
    );
    return localFile.copy(backupFile.path);
  }

  Future<void> _writeFileAtomically(File target, Uint8List bytes) async {
    final parent = target.parent;
    if (!parent.existsSync()) {
      await parent.create(recursive: true);
    }
    final tmp = File('${target.path}.sync_tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);
  }

  String _buildConflictCopyPath(String originalPath) {
    final sepIdx = originalPath.lastIndexOf(Platform.pathSeparator);
    final dir = sepIdx >= 0 ? originalPath.substring(0, sepIdx) : '.';
    final name = sepIdx >= 0 ? originalPath.substring(sepIdx + 1) : originalPath;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    final now = DateTime.now().toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    final ts =
        '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
    return '$dir${Platform.pathSeparator}$stem.conflict_$ts$ext';
  }

  void _upsertConflict(CloudSyncConflict conflict) {
    _conflicts.removeWhere((c) => c.relativePath == conflict.relativePath);
    _conflicts.add(conflict);
  }

  void _recordEvent(String message, {bool isError = false}) {
    _recentEvents.insert(
      0,
      CloudSyncEvent(
        timestampUtc: DateTime.now().toUtc(),
        message: message,
        isError: isError,
      ),
    );
    if (_recentEvents.length > _maxEventLogSize) {
      _recentEvents.removeRange(_maxEventLogSize, _recentEvents.length);
    }
  }

  Future<T> _runExclusive<T>(Future<T> Function() action) async {
    _isSyncing = true;
    notifyListeners();
    try {
      return await action();
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  void _notify() => notifyListeners();

  String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }
}
