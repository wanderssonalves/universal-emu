part of 'cloud_sync_service.dart';

/// Per-game Steam Cloud status states exposed to Details, Library, and Player UI.
enum GameCloudState {
  disconnected,
  synced,
  syncing,
  pendingOffline,
  conflict,
}

/// Snapshot of a single game's cloud synchronization health.
class GameCloudStatus {
  final GameCloudState state;
  final DateTime? lastModifiedUtc;
  final String? sourceDevice;
  final int pendingCount;
  final List<CloudSyncConflict> conflicts;

  const GameCloudStatus({
    required this.state,
    this.lastModifiedUtc,
    this.sourceDevice,
    this.pendingCount = 0,
    this.conflicts = const <CloudSyncConflict>[],
  });

  bool get isConnected => state != GameCloudState.disconnected;
  bool get isSynced => state == GameCloudState.synced;
  bool get isSyncing => state == GameCloudState.syncing;
  bool get isPendingOffline => state == GameCloudState.pendingOffline;
  bool get hasConflict => state == GameCloudState.conflict;
}

/// Result returned by [CloudSyncHooksExtension.syncBeforeGameLaunch].
class PreLaunchSyncResult {
  final CloudSyncSummary summary;
  final List<CloudSyncConflict> gameConflicts;
  final bool timedOut;

  const PreLaunchSyncResult({
    this.summary = const CloudSyncSummary(),
    this.gameConflicts = const <CloudSyncConflict>[],
    this.timedOut = false,
  });

  bool get hasConflict => gameConflicts.isNotEmpty;
}

/// Steam Cloud-style automatic lifecycle hooks and per-game status queries for
/// [CloudSyncService].
extension CloudSyncHooksExtension on CloudSyncService {
  /// Extracts the canonical ROM file stem (without directory or extension),
  /// falling back to a filesystem-safe version of [fallbackTitle].
  static String extractGameStem(
    String? romPath, {
    String fallbackTitle = '',
  }) {
    if (romPath != null && romPath.trim().isNotEmpty) {
      final normalized = romPath.trim().replaceAll('\\', '/');
      final slash = normalized.lastIndexOf('/');
      final base = slash >= 0 ? normalized.substring(slash + 1) : normalized;
      final dot = base.lastIndexOf('.');
      final stem = dot > 0 ? base.substring(0, dot) : base;
      if (stem.trim().isNotEmpty) {
        return stem.trim();
      }
    }
    return sanitizeSaveTitle(fallbackTitle);
  }

  /// Mirrors the safe save-state title prefix used by `PlayerSessionController`.
  static String sanitizeSaveTitle(String title) {
    final cleaned = title.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return cleaned.isEmpty ? 'game' : cleaned;
  }

  static bool _fileMatchesGame(
    String fileName, {
    required String gameStem,
    String? gameTitle,
  }) {
    final dot = fileName.lastIndexOf('.');
    final candidateStem =
        (dot > 0 ? fileName.substring(0, dot) : fileName).toLowerCase();
    // Strip `.conflict_YYYYMMDD_HHMMSS` if present.
    final cleanStem = candidateStem.split('.conflict_').first;

    final needle = gameStem.trim().toLowerCase();
    if (needle.isNotEmpty) {
      if (cleanStem == needle || cleanStem.startsWith('${needle}_slot')) {
        return true;
      }
    }

    final safeNeedle = sanitizeSaveTitle(needle).toLowerCase();
    if (safeNeedle.isNotEmpty && safeNeedle != 'game') {
      if (cleanStem == safeNeedle ||
          cleanStem.startsWith('${safeNeedle}_slot')) {
        return true;
      }
    }

    if (gameTitle != null && gameTitle.trim().isNotEmpty) {
      final safeTitle = sanitizeSaveTitle(gameTitle).toLowerCase();
      if (cleanStem == safeTitle || cleanStem.startsWith('${safeTitle}_slot')) {
        return true;
      }
    }
    return false;
  }

  /// Convenience alias for [syncAll] used by pull-to-refresh and quick sheets.
  Future<CloudSyncSummary> syncNow() => syncAll();

  /// Initializes [CloudSyncService] on app startup and triggers a non-blocking
  /// background sync when connected with `autoSync == true`.
  Future<void> syncOnAppStart() async {
    try {
      if (!_initialized) {
        await initialize();
      }
      if (_isConnected && _manifest.autoSync && !_isSyncing) {
        unawaited(
          syncAll().catchError((_) => const CloudSyncSummary()),
        );
      }
    } catch (_) {
      // Never block or crash app startup on cloud errors.
    }
  }

  /// Flushes queued offline uploads in background when the app resumes.
  Future<void> flushPendingOnResume() async {
    try {
      if (!_initialized) {
        await initialize();
      }
      if (_isConnected &&
          _manifest.autoSync &&
          !_isSyncing &&
          _manifest.pendingUploads.isNotEmpty) {
        unawaited(
          syncAll().catchError((_) => const CloudSyncSummary()),
        );
      }
    } catch (_) {}
  }

  /// Fast pre-launch check bounded by [timeout] (default 3s):
  /// - Automatically downloads newer saves from Google Drive (backing up local).
  /// - Surfaces any conflicts for `(coreId, gameStem)` before emulator boot.
  /// - Falls back immediately without blocking game launch if offline or slow.
  Future<PreLaunchSyncResult> syncBeforeGameLaunch({
    required String coreId,
    required String gameStem,
    String? gameTitle,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!_initialized) {
      await initialize();
    }
    if (!_isConnected || !_manifest.autoSync) {
      return PreLaunchSyncResult(
        gameConflicts: _conflictsForGame(
          coreId: coreId,
          gameStem: gameStem,
          gameTitle: gameTitle,
        ),
      );
    }

    try {
      final summary = await _runExclusive(
        () => _syncCoreAndRootIfNeeded(
          coreId: coreId,
          gameStem: gameStem,
          gameTitle: gameTitle,
          queueOnFailure: false,
          checkRemoteRoot: true,
        ),
      ).timeout(timeout);

      return PreLaunchSyncResult(
        summary: summary,
        gameConflicts: _conflictsForGame(
          coreId: coreId,
          gameStem: gameStem,
          gameTitle: gameTitle,
        ),
      );
    } on TimeoutException {
      _recordEvent(
        'Sync pré-jogo ($coreId/$gameStem) excedeu ${timeout.inSeconds}s; abrindo jogo sem bloquear.',
      );
      _notify();
      return PreLaunchSyncResult(
        summary: const CloudSyncSummary(
          errors: <String>['Timeout no sync pré-lançamento'],
        ),
        gameConflicts: _conflictsForGame(
          coreId: coreId,
          gameStem: gameStem,
          gameTitle: gameTitle,
        ),
        timedOut: true,
      );
    } catch (e) {
      _recordEvent(
        'Sync pré-jogo ($coreId/$gameStem) ignorado: $e',
        isError: true,
      );
      _notify();
      return PreLaunchSyncResult(
        summary: CloudSyncSummary(errors: <String>[e.toString()]),
        gameConflicts: _conflictsForGame(
          coreId: coreId,
          gameStem: gameStem,
          gameTitle: gameTitle,
        ),
      );
    }
  }

  /// Debounced background upload triggered after game exit (once SRAM is
  /// flushed), confirmed Save State write, app pause, or external app return.
  Future<CloudSyncSummary> syncAfterGameSaveOrExit({
    required String coreId,
    required String gameStem,
    String? gameTitle,
    Duration debounce = const Duration(milliseconds: 500),
    bool forceWhenManual = false,
  }) {
    final key = '$coreId::$gameStem';
    _debounceTimers.remove(key)?.cancel();
    final completer = _debounceCompleters.putIfAbsent(
      key,
      () => Completer<CloudSyncSummary>(),
    );

    Future<void> runNow() async {
      _debounceTimers.remove(key);
      final activeCompleter = _debounceCompleters.remove(key);
      try {
        if (!_initialized) {
          await initialize();
        }
        if (!_isConnected || (!_manifest.autoSync && !forceWhenManual)) {
          activeCompleter?.complete(const CloudSyncSummary());
          return;
        }
        final res = await _runExclusive(
          () => _syncCoreAndRootIfNeeded(
            coreId: coreId,
            gameStem: gameStem,
            gameTitle: gameTitle,
            queueOnFailure: true,
            checkRemoteRoot: false,
          ),
        );
        activeCompleter?.complete(res);
      } catch (e) {
        activeCompleter?.complete(
          CloudSyncSummary(errors: <String>[e.toString()]),
        );
      }
    }

    if (debounce <= Duration.zero) {
      unawaited(runNow());
    } else {
      _debounceTimers[key] = Timer(debounce, () {
        unawaited(runNow());
      });
    }
    return completer.future;
  }

  /// Computes the Steam Cloud-style status for a specific game `(coreId, gameStem)`.
  GameCloudStatus getGameCloudStatus(
    String coreId,
    String gameStem, {
    String? gameTitle,
  }) {
    if (!_isConnected) {
      return const GameCloudStatus(state: GameCloudState.disconnected);
    }

    final gameConflicts = _conflictsForGame(
      coreId: coreId,
      gameStem: gameStem,
      gameTitle: gameTitle,
    );
    if (gameConflicts.isNotEmpty) {
      return GameCloudStatus(
        state: GameCloudState.conflict,
        lastModifiedUtc: gameConflicts.first.remoteModifiedUtc,
        sourceDevice: gameConflicts.first.remoteDevice,
        conflicts: gameConflicts,
      );
    }

    var pendingForGame = 0;
    for (final rel in _manifest.pendingUploads) {
      if (_relativePathMatchesGame(
        rel,
        coreId: coreId,
        gameStem: gameStem,
        gameTitle: gameTitle,
      )) {
        pendingForGame++;
      }
    }
    if (pendingForGame > 0) {
      return GameCloudStatus(
        state: GameCloudState.pendingOffline,
        pendingCount: pendingForGame,
      );
    }

    if (_isSyncing) {
      return const GameCloudStatus(state: GameCloudState.syncing);
    }

    DateTime? latestTs;
    for (final entry in _manifest.entries.values) {
      if (_relativePathMatchesGame(
        entry.relativePath,
        coreId: coreId,
        gameStem: gameStem,
        gameTitle: gameTitle,
      )) {
        final ts = entry.remoteModifiedUtc ?? entry.localModifiedUtc;
        if (latestTs == null || ts.isAfter(latestTs)) {
          latestTs = ts;
        }
      }
    }

    return GameCloudStatus(
      state: GameCloudState.synced,
      lastModifiedUtc: latestTs ?? _manifest.lastSyncUtc,
    );
  }

  List<CloudSyncConflict> _conflictsForGame({
    required String coreId,
    required String gameStem,
    String? gameTitle,
  }) {
    return _conflicts
        .where(
          (c) => _relativePathMatchesGame(
            c.relativePath,
            coreId: coreId,
            gameStem: gameStem,
            gameTitle: gameTitle,
          ),
        )
        .toList(growable: false);
  }

  bool _relativePathMatchesGame(
    String relativePath, {
    required String coreId,
    required String gameStem,
    String? gameTitle,
  }) {
    final slash = relativePath.indexOf('/');
    if (slash <= 0) return false;
    final bucket = relativePath.substring(0, slash);
    final subPath = relativePath.substring(slash + 1);
    final extraBuckets = CloudSaveScanner.extraBucketsForCore(coreId);
    final bucketLower = bucket.toLowerCase();
    final isExtraBucket =
        extraBuckets.any((b) => b.toLowerCase() == bucketLower);
    if (bucketLower != coreId.toLowerCase() &&
        bucket != CloudSyncService.rootSavesBucket &&
        !isExtraBucket) {
      return false;
    }
    if (isExtraBucket && subPath.contains('/')) {
      return true;
    }
    final baseFile = subPath.contains('/')
        ? subPath.substring(subPath.lastIndexOf('/') + 1)
        : subPath;
    return _fileMatchesGame(
      baseFile,
      gameStem: gameStem,
      gameTitle: gameTitle,
    );
  }

  Future<CloudSyncSummary> _syncCoreAndRootIfNeeded({
    required String coreId,
    required String gameStem,
    String? gameTitle,
    required bool queueOnFailure,
    required bool checkRemoteRoot,
  }) async {
    var uploaded = 0;
    var downloaded = 0;
    var conflicts = 0;
    var skipped = 0;
    var queued = 0;
    final errors = <String>[];

    void accumulate(CloudSyncSummary res) {
      uploaded += res.uploaded;
      downloaded += res.downloaded;
      conflicts += res.conflicts;
      skipped += res.skipped;
      queued += res.queued;
      errors.addAll(res.errors);
    }

    // Linux/Android filesystems are case-sensitive (`citra` != `Citra`), whereas
    // Windows NTFS / macOS APFS resolve `saves/citra` and `saves/Citra` to the
    // same physical directory. Only fold case on case-insensitive OSes!
    final caseSensitiveFs = !Platform.isWindows && !Platform.isMacOS;
    String bucketKey(String b) => caseSensitiveFs ? b : b.toLowerCase();

    final syncedBuckets = <String>{};

    // If `coreId` has a canonical directory casing created by the core on
    // case-sensitive Android/Linux (e.g. `citra` -> `Citra`), prefer that
    // canonical bucket when `saves/<coreId>` does not exist as a distinct dir.
    var primaryBucket = coreId;
    final canonicalPrimary = CloudSaveScanner.canonicalRemoteBucket(coreId);
    if (canonicalPrimary != coreId && !_coreDirectoryFor(coreId).existsSync()) {
      primaryBucket = canonicalPrimary;
    }

    syncedBuckets.add(bucketKey(primaryBucket));
    final primary = await _syncCoreInternal(
      primaryBucket,
      queueOnFailure: queueOnFailure,
    );
    accumulate(primary);
    if (coreId == CloudSyncService.rootSavesBucket || !_isConnected) {
      return primary;
    }

    final extraBuckets = CloudSaveScanner.extraBucketsForCore(coreId);
    Set<String>? remoteFolderNames;
    Future<Set<String>> getRemoteFolders() async {
      if (remoteFolderNames != null) return remoteFolderNames!;
      try {
        final savesFolderId = await _api.ensureFolderPath(
          const <String>['UniversalEmu', 'Saves'],
        );
        final children = await _api.listFiles(savesFolderId);
        remoteFolderNames = <String>{
          for (final c in children)
            if (c.isFolder) c.name,
        };
      } catch (_) {
        remoteFolderNames = const <String>{};
      }
      return remoteFolderNames!;
    }

    for (final extra in extraBuckets) {
      if (!_isConnected) break;
      if (!syncedBuckets.add(bucketKey(extra))) continue;
      final localExtraDir = _coreDirectoryFor(extra);
      var shouldSyncExtra = localExtraDir.existsSync();
      if (!shouldSyncExtra && checkRemoteRoot && errors.isEmpty) {
        final remoteFolders = await getRemoteFolders();
        shouldSyncExtra = caseSensitiveFs
            ? remoteFolders.contains(extra)
            : remoteFolders.any((r) => r.toLowerCase() == extra.toLowerCase());
      }
      if (shouldSyncExtra) {
        accumulate(
          await _syncCoreInternal(extra, queueOnFailure: queueOnFailure),
        );
      }
    }

    if (!_isConnected) {
      return CloudSyncSummary(
        uploaded: uploaded,
        downloaded: downloaded,
        conflicts: conflicts,
        skipped: skipped,
        queued: queued,
        errors: errors,
      );
    }

    var shouldSyncRoot = await _hasMatchingLocalRootSave(
      gameStem: gameStem,
      gameTitle: gameTitle,
    );

    if (!shouldSyncRoot && checkRemoteRoot && errors.isEmpty) {
      final remoteFolders = await getRemoteFolders();
      shouldSyncRoot = remoteFolders.contains(CloudSyncService.rootSavesBucket);
    }

    if (shouldSyncRoot &&
        syncedBuckets.add(bucketKey(CloudSyncService.rootSavesBucket))) {
      accumulate(
        await _syncCoreInternal(
          CloudSyncService.rootSavesBucket,
          queueOnFailure: queueOnFailure,
        ),
      );
    }

    return CloudSyncSummary(
      uploaded: uploaded,
      downloaded: downloaded,
      conflicts: conflicts,
      skipped: skipped,
      queued: queued,
      errors: errors,
    );
  }

  Future<bool> _hasMatchingLocalRootSave({
    required String gameStem,
    String? gameTitle,
  }) async {
    final rootDir = Directory(_savesDir);
    if (!rootDir.existsSync()) return false;
    await for (final entity in rootDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = _baseName(entity.path);
      if (name.startsWith('.') || name.contains('.conflict_')) continue;
      if (!_fileMatchesGame(name, gameStem: gameStem, gameTitle: gameTitle)) {
        continue;
      }
      final stat = await entity.stat();
      if (isEligibleFile(name, stat.size)) {
        return true;
      }
    }
    return false;
  }
}
