import 'dart:convert';

import '../../features/cores/cores_screen.dart';

/// Parses the single-source-of-truth `assets/cores_catalog.json` into typed
/// [CoreItem] entries.
class CoreCatalogParser {
  const CoreCatalogParser._();

  /// Parses [jsonStr] (either a `{"cores": [...]}` object or a top-level JSON
  /// list) into a list of [CoreItem] instances.
  ///
  /// Returns an empty list if [jsonStr] is empty or malformed.
  static List<CoreItem> parse(String jsonStr) {
    if (jsonStr.trim().isEmpty) return const <CoreItem>[];

    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonStr);
    } catch (_) {
      return const <CoreItem>[];
    }

    final List<dynamic> rawCores;
    if (decoded is Map<String, dynamic> && decoded['cores'] is List<dynamic>) {
      rawCores = decoded['cores'] as List<dynamic>;
    } else if (decoded is List<dynamic>) {
      rawCores = decoded;
    } else {
      return const <CoreItem>[];
    }

    final items = <CoreItem>[];
    for (final entry in rawCores) {
      if (entry is! Map<String, dynamic>) continue;

      final id = (entry['id'] as String?)?.trim() ?? '';
      final name = (entry['name'] as String?)?.trim() ?? '';
      final system = (entry['system'] as String?)?.trim() ?? '';
      if (id.isEmpty || name.isEmpty || system.isEmpty) continue;

      final extensions = <String>[];
      final rawExtensions = entry['extensions'];
      if (rawExtensions is List<dynamic>) {
        for (final raw in rawExtensions) {
          final normalized = _normalizeExt(raw.toString());
          if (normalized.isNotEmpty && !extensions.contains(normalized)) {
            extensions.add(normalized);
          }
        }
      }

      final requiresBios = entry['requires_bios'] == true;

      final rawVersion = (entry['version'] as String?)?.trim();
      final rawBackend = (entry['backend'] as String?)?.trim();
      final version = (rawVersion != null && rawVersion.isNotEmpty)
          ? rawVersion
          : (rawBackend != null && rawBackend.isNotEmpty)
              ? rawBackend
              : 'v1.0.0';

      items.add(
        CoreItem(
          id: id,
          name: name,
          system: system,
          extensions: List<String>.unmodifiable(extensions),
          requiresBios: requiresBios,
          version: version,
        ),
      );
    }

    return List<CoreItem>.unmodifiable(items);
  }

  static String _normalizeExt(String raw) {
    var ext = raw.trim().toLowerCase();
    while (ext.startsWith('.')) {
      ext = ext.substring(1);
    }
    return ext;
  }
}
