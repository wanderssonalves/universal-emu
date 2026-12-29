/// Shared formatting utilities for Cloud Sync cards, sheets, and dialogs.
class CloudSyncFormatters {
  CloudSyncFormatters._();

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String formatTimestamp(
    DateTime? utc, {
    String neverSyncedLabel = 'Nunca sincronizado',
  }) {
    if (utc == null) return neverSyncedLabel;
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static String formatRelativeTime(
    DateTime? utc, {
    bool english = false,
    String? neverLabel,
    String? justNowLabel,
  }) {
    if (utc == null) {
      return neverLabel ?? (english ? 'Never synced' : 'Nunca sincronizado');
    }
    final diff = DateTime.now().toUtc().difference(utc.toUtc());
    if (diff.inSeconds < 60) {
      return justNowLabel ?? (english ? 'just now' : 'agora mesmo');
    }
    if (diff.inMinutes < 60) {
      return english ? '${diff.inMinutes}m ago' : 'há ${diff.inMinutes} min';
    }
    if (diff.inHours < 24) {
      return english ? '${diff.inHours}h ago' : 'há ${diff.inHours} h';
    }
    return english ? '${diff.inDays}d ago' : 'há ${diff.inDays} d';
  }

  static String formatDateTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  static String formatEventTime(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }
}
