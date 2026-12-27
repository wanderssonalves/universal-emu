import 'dart:convert';
import 'dart:io';

import '../models/core_item.dart';
import '../models/game_item.dart';

enum LibraryLoadStatus { firstRun, empty, loaded, corrupt }

class LibraryLoadResult {
  final LibraryLoadStatus status;
  final List<GameItem> games;
  final String? backupPath;
  final String? errorMessage;

  const LibraryLoadResult({
    required this.status,
    this.games = const <GameItem>[],
    this.backupPath,
    this.errorMessage,
  });
}

class LibraryPersistence {
  /// Distinguishes first run (no file), empty library, valid loaded library,
  /// and corrupt JSON (preserving the corrupt file as a `.bak` backup).
  static Future<LibraryLoadResult> loadFromJson(
    String? rawJson, {
    String? dataRootDir,
    Future<String?> Function(String corruptContent)? onBackupCorrupt,
  }) async {
    if (rawJson == null) {
      return const LibraryLoadResult(status: LibraryLoadStatus.firstRun);
    }
    if (rawJson.trim().isEmpty) {
      return const LibraryLoadResult(status: LibraryLoadStatus.empty);
    }

    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List<dynamic>) {
        throw const FormatException('Raiz de library.json não é uma lista JSON.');
      }
      final games = <GameItem>[];
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Entrada inválida em library.json.');
        }
        games.add(GameItem.fromJson(item));
      }
      if (games.isEmpty) {
        return const LibraryLoadResult(status: LibraryLoadStatus.empty);
      }
      return LibraryLoadResult(
        status: LibraryLoadStatus.loaded,
        games: games,
      );
    } catch (e) {
      String? backupPath;
      if (onBackupCorrupt != null) {
        backupPath = await onBackupCorrupt(rawJson);
      } else if (dataRootDir != null && dataRootDir.isNotEmpty) {
        backupPath = await preserveCorruptLibraryBackup(dataRootDir, rawJson);
      }
      return LibraryLoadResult(
        status: LibraryLoadStatus.corrupt,
        games: const <GameItem>[],
        backupPath: backupPath,
        errorMessage: e.toString(),
      );
    }
  }

  /// Writes a timestamped backup of a corrupt `library.json` in [dataRootDir]
  /// so the user's data is never silently overwritten or lost.
  static Future<String?> preserveCorruptLibraryBackup(
    String dataRootDir,
    String corruptContent,
  ) async {
    try {
      final dir = Directory(dataRootDir);
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final ts = DateTime.now()
          .toUtc()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      final path =
          '$dataRootDir${Platform.pathSeparator}library.json.corrupt.$ts.bak';
      await File(path).writeAsString(corruptContent, flush: true);
      return path;
    } catch (_) {
      return null;
    }
  }
}

class CatalogExtensions {
  /// Derives the complete set of supported ROM extensions (lowercase, without
  /// leading dot) from `assets/cores_catalog.json` merged with [fallbackCatalog].
  static Set<String> derive({
    required String catalogJson,
    required Iterable<CoreItem> fallbackCatalog,
  }) {
    final result = <String>{};
    for (final core in fallbackCatalog) {
      for (final ext in core.extensions) {
        final norm = _normalizeExt(ext);
        if (norm.isNotEmpty) result.add(norm);
      }
    }

    if (catalogJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(catalogJson);
        final list = decoded is List<dynamic>
            ? decoded
            : (decoded is Map<String, dynamic> &&
                    decoded['cores'] is List<dynamic>
                ? decoded['cores'] as List<dynamic>
                : const <dynamic>[]);
        for (final entry in list) {
          if (entry is! Map<String, dynamic>) continue;
          final exts = entry['extensions'];
          if (exts is List<dynamic>) {
            for (final ext in exts) {
              final norm = _normalizeExt(ext.toString());
              if (norm.isNotEmpty) result.add(norm);
            }
          }
        }
      } catch (_) {
        // Keep fallback extensions if catalog JSON is malformed.
      }
    }

    return result;
  }

  static bool isSupportedPath(String path, Set<String> allowedExtensions) {
    final lower = path.toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot < 0 || dot == lower.length - 1) return false;
    final ext = lower.substring(dot + 1);
    return allowedExtensions.contains(ext);
  }

  static String _normalizeExt(String raw) {
    var s = raw.trim().toLowerCase();
    while (s.startsWith('.')) {
      s = s.substring(1);
    }
    return s;
  }
}
