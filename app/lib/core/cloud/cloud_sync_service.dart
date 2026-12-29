import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../bridge/native_bridge.dart';
import 'cloud_sync_manifest.dart';
import 'google_drive_auth.dart';
import 'google_drive_client.dart';

part 'cloud_sync_hooks.dart';

/// Resolution choices when both local and remote copies diverged since last sync.
enum CloudConflictResolution {
  keepLocal,
  useRemote,
  keepBoth,
}

/// Represents a 3-way merge conflict where local and remote saves both changed
/// differently relative to [CloudSyncManifestEntry.lastSyncedSha256].
class CloudSyncConflict {
  final String relativePath;
  final String coreId;
  final String fileName;
  final String localFilePath;
  final String localSha256;
  final int localSizeBytes;
  final DateTime localModifiedUtc;
  final String remoteFileId;
  final String remoteSha256;
  final int remoteSizeBytes;
  final DateTime remoteModifiedUtc;
  final String? remoteDevice;

  const CloudSyncConflict({
    required this.relativePath,
    required this.coreId,
    required this.fileName,
    required this.localFilePath,
    required this.localSha256,
    required this.localSizeBytes,
    required this.localModifiedUtc,
    required this.remoteFileId,
    required this.remoteSha256,
    required this.remoteSizeBytes,
    required this.remoteModifiedUtc,
    this.remoteDevice,
  });
}

/// Compact audit entry for UI display of recent cloud sync activity/errors.
class CloudSyncEvent {
  final DateTime timestampUtc;
  final String message;
  final bool isError;

  const CloudSyncEvent({
    required this.timestampUtc,
    required this.message,
    this.isError = false,
  });
}

/// Aggregate result of a sync pass.
class CloudSyncSummary {
  final int uploaded;
  final int downloaded;
  final int conflicts;
  final int skipped;
  final int queued;
  final List<String> errors;

  const CloudSyncSummary({
    this.uploaded = 0,
    this.downloaded = 0,
    this.conflicts = 0,
    this.skipped = 0,
    this.queued = 0,
    this.errors = const <String>[],
  });

  bool get hasErrors => errors.isNotEmpty;
}

/// Orchestrates Google Drive cloud save synchronization using 3-way SHA-256 merge,
/// pre-overwrite backups in `saves/.cloud_backups/`, and offline upload queueing.
class CloudSyncService extends ChangeNotifier {
  static const Set<String> batterySaveExtensions = <String>{
    '.srm',
    '.sav',
    '.mcr',
    '.eep',
    '.fla',
    '.dsv',
    '.rtc',
    '.nv',
  };

  static final RegExp _saveStateExtPattern = RegExp(r'^\.state[0-9]?$');
  static const String backupsDirName = '.cloud_backups';
  static const String rootSavesBucket = '_root';
  static const int _maxEventLogSize = 20;

  static final CloudSyncService instance = CloudSyncService._singleton();

  final String _savesDir;
  final String _dataRootDir;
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
      : _savesDir = NativeBridge.instance.savesDir,
        _dataRootDir = NativeBridge.instance.dataRootDir,
        _deviceName = _defaultDeviceName(),
        _isConnected = false,
        _authStore = GoogleDriveAuthStore(
          dataRootDir: NativeBridge.instance.dataRootDir,
        ) {
    _api = GoogleDriveClient(
      accessTokenProvider: _authStore!.getValidAccessToken,
    );
  }

  /// Testable constructor allowing injection of a fake [CloudDriveApi] and
  /// isolated temp directories (zero real network or global state).
  CloudSyncService.forTest({
    required CloudDriveApi api,
    required String savesDir,
    required String dataRootDir,
    String deviceName = 'test-device',
    bool isConnected = true,
    String? accountEmail = 'tester@example.com',
  })  : _savesDir = savesDir,
        _dataRootDir = dataRootDir,
        _deviceName = deviceName,
        _authStore = null,
        _isConnected = isConnected,
        _accountEmail = accountEmail {
    _api = api;
  }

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

  /// Loads persisted manifest and encrypted OAuth credentials (if present).
  Future<void> initialize() async {
    _manifest = await CloudSyncManifest.load(_dataRootDir);
    final store = _authStore;
    if (store != null) {
      final tokens = await store.load();
      _isConnected = tokens != null;
      _accountEmail = tokens?.accountEmail;
    }
    _initialized = true;
    notifyListeners();
  }

  /// Starts interactive OAuth2 PKCE authentication with Google Drive.
  Future<bool> connect() async {
    final store = _authStore;
    if (store == null) {
      _isConnected = true;
      notifyListeners();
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

  /// Returns whether a file name + size is eligible for cloud synchronization.
  bool isEligibleFile(String fileName, int sizeBytes) {
    final lower = fileName.toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot < 0) return false;
    final ext = lower.substring(dot);
    if (batterySaveExtensions.contains(ext)) {
      return true;
    }
    if (_saveStateExtPattern.hasMatch(ext)) {
      return _manifest.includeSaveStates &&
          sizeBytes <= _manifest.maxSaveStateBytes;
    }
    return false;
  }

  /// Fast pre-launch sync for [coreId] bounded by [timeout] (default 4s) so
  /// game boot never hangs on slow or offline connections.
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
      _recordEvent('Sync pré-lançamento ($coreId) ignorado: $e', isError: true);
      notifyListeners();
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

  /// Synchronizes all local and remote cores and flushes any queued offline uploads.
  Future<CloudSyncSummary> syncAll() async {
    if (!_initialized) await initialize();
    if (!_isConnected) {
      return const CloudSyncSummary(
        errors: <String>['Google Drive não conectado.'],
      );
    }

    return _runExclusive(() async {
      var uploaded = 0;
      var downloaded = 0;
      var conflicts = 0;
      var skipped = 0;
      var queued = 0;
      final errors = <String>[];

      final coreIds = <String>{};

      // 1. Local core directories (and direct root save files) inside savesDir.
      final savesRoot = Directory(_savesDir);
      if (savesRoot.existsSync()) {
        var hasRootEligibleFile = false;
        await for (final entity in savesRoot.list(followLinks: false)) {
          if (entity is Directory) {
            final name = _baseName(entity.path);
            if (name.isEmpty || name.startsWith('.') || name == backupsDirName) {
              continue;
            }
            coreIds.add(name);
          } else if (entity is File && !hasRootEligibleFile) {
            final name = _baseName(entity.path);
            if (!name.startsWith('.') && !name.contains('.conflict_')) {
              final stat = await entity.stat();
              if (isEligibleFile(name, stat.size)) {
                hasRootEligibleFile = true;
              }
            }
          }
        }
        if (hasRootEligibleFile) {
          coreIds.add(rootSavesBucket);
        }
      }

      // 2. Cores referenced in pendingUploads.
      for (final rel in _manifest.pendingUploads) {
        final slash = rel.indexOf('/');
        if (slash > 0) {
          coreIds.add(rel.substring(0, slash));
        }
      }

      // 3. Remote core directories inside UniversalEmu/Saves/.
      try {
        final remoteSavesFolderId =
            await _api.ensureFolderPath(const <String>['UniversalEmu', 'Saves']);
        final remoteChildren = await _api.listFiles(remoteSavesFolderId);
        for (final child in remoteChildren) {
          if (child.isFolder &&
              child.name.isNotEmpty &&
              !child.name.startsWith('.')) {
            coreIds.add(child.name);
          }
        }
      } catch (e) {
        errors.add(e.toString());
        _lastError = e.toString();
        _recordEvent('Erro ao listar pastas remotas: $e', isError: true);
        // Queue any local eligible files if we failed to reach remote.
        queued += await _queueAllLocalChangedFiles(coreIds);
        await _manifest.save(_dataRootDir);
        return CloudSyncSummary(
          queued: queued,
          errors: errors,
        );
      }

      final sortedCores = coreIds.toList()..sort();
      for (final coreId in sortedCores) {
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
              'ue_device': _deviceName,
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
    final localFiles = await _scanEligibleLocalFiles(coreDir, coreId);

    String remoteFolderId;
    Map<String, CloudDriveFile> remoteByName;
    try {
      remoteFolderId = await _api.ensureFolderPath(
        <String>['UniversalEmu', 'Saves', coreId],
      );
      final remoteList = await _api.listFiles(remoteFolderId);
      remoteByName = <String, CloudDriveFile>{
        for (final f in remoteList)
          if (!f.isFolder && isEligibleFile(f.name, f.sizeBytes)) f.name: f,
      };
    } catch (e) {
      errors.add(e.toString());
      _lastError = e.toString();
      if (queueOnFailure) {
        queued += _queueChangedLocalFilesForCore(
          localFiles,
          coreIdOverride: coreId,
        );
        await _manifest.save(_dataRootDir);
        _recordEvent(
          'Offline ao sincronizar $coreId; $queued arquivo(s) na fila.',
          isError: true,
        );
      }
      return CloudSyncSummary(queued: queued, errors: errors);
    }

    final allNames = <String>{
      ...localFiles.keys,
      ...remoteByName.keys,
    }.toList()
      ..sort();

    for (final fileName in allNames) {
      final relPath = '$coreId/$fileName';
      final local = localFiles[fileName];
      final remote = remoteByName[fileName];
      final manifestEntry = _manifest.entries[relPath];
      final lastSyncedSha = manifestEntry?.lastSyncedSha256;

      try {
        if (local != null && remote == null) {
          // Local-only -> upload
          final created = await _api.uploadFile(
            parentFolderId: remoteFolderId,
            name: fileName,
            bytes: local.bytes,
            appProperties: <String, String>{
              'ue_sha256': local.sha256,
              'ue_device': _deviceName,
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
          // Remote-only -> download
          final targetFile = File('${coreDir.path}${Platform.pathSeparator}$fileName');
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
          // Both exist -> exact 3-way SHA-256 merge.
          final remoteSha = remote.sha256 ??
              sha256Hex(await _api.downloadFile(remote.id));

          if (local.sha256 == remoteSha) {
            // Identical -> no-op, just keep manifest up to date.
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
            // Local unchanged, remote changed -> backup local + download remote.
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
            // Remote unchanged, local changed -> upload local update.
            final updated = await _api.updateFile(
              fileId: remote.id,
              bytes: local.bytes,
              appProperties: <String, String>{
                'ue_sha256': local.sha256,
                'ue_device': _deviceName,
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
            // Both changed differently (or diverged with no common baseline) -> conflict!
            final conflict = CloudSyncConflict(
              relativePath: relPath,
              coreId: coreId,
              fileName: fileName,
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

  Future<Map<String, _LocalSaveFile>> _scanEligibleLocalFiles(
    Directory coreDir,
    String coreId,
  ) async {
    final result = <String, _LocalSaveFile>{};
    if (!coreDir.existsSync()) return result;

    await for (final entity in coreDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = _baseName(entity.path);
      if (name.startsWith('.') || name.contains('.conflict_')) continue;
      final stat = await entity.stat();
      if (!isEligibleFile(name, stat.size)) continue;
      final bytes = await entity.readAsBytes();
      result[name] = _LocalSaveFile(
        file: entity,
        name: name,
        bytes: bytes,
        sha256: sha256Hex(bytes),
        modifiedUtc: stat.modified.toUtc(),
      );
    }
    return result;
  }

  Directory _coreDirectoryFor(String coreId) => coreId == rootSavesBucket
      ? Directory(_savesDir)
      : Directory('$_savesDir${Platform.pathSeparator}$coreId');

  int _queueChangedLocalFilesForCore(
    Map<String, _LocalSaveFile> localFiles, {
    String? coreIdOverride,
  }) {
    var count = 0;
    for (final local in localFiles.values) {
      final bucket = coreIdOverride ?? _baseName(local.file.parent.path);
      final relPath = '$bucket/${local.name}';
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
      final locals = await _scanEligibleLocalFiles(coreDir, coreId);
      count += _queueChangedLocalFilesForCore(
        locals,
        coreIdOverride: coreId,
      );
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

class _LocalSaveFile {
  final File file;
  final String name;
  final Uint8List bytes;
  final String sha256;
  final DateTime modifiedUtc;

  const _LocalSaveFile({
    required this.file,
    required this.name,
    required this.bytes,
    required this.sha256,
    required this.modifiedUtc,
  });
}
