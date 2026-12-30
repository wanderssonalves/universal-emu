/// Resolution choices when both local and remote copies diverged since last sync.
enum CloudConflictResolution {
  keepLocal,
  useRemote,
  keepBoth,
}

/// Represents a 3-way merge conflict where local and remote saves both changed
/// differently relative to `CloudSyncManifestEntry.lastSyncedSha256`.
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
