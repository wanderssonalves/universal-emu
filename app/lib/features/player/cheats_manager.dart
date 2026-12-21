import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/bridge/native_bridge.dart';

/// Represents a single cheat entry compatible with Libretro `.cht` files and native FFI.
class CheatEntry {
  final int index;
  final String desc;
  final String code;
  final bool enabled;

  const CheatEntry({
    required this.index,
    required this.desc,
    required this.code,
    this.enabled = false,
  });

  CheatEntry copyWith({
    int? index,
    String? desc,
    String? code,
    bool? enabled,
  }) {
    return CheatEntry(
      index: index ?? this.index,
      desc: desc ?? this.desc,
      code: code ?? this.code,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'index': index,
        'desc': desc,
        'code': code,
        'enabled': enabled,
      };

  factory CheatEntry.fromJson(Map<String, dynamic> json) {
    return CheatEntry(
      index: (json['index'] as num?)?.toInt() ?? 0,
      desc: (json['desc'] as String?) ?? '',
      code: (json['code'] as String?) ?? '',
      enabled: (json['enabled'] as bool?) ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CheatEntry &&
        other.index == index &&
        other.desc == desc &&
        other.code == code &&
        other.enabled == enabled;
  }

  @override
  int get hashCode => Object.hash(index, desc, code, enabled);
}

/// Manages Libretro `.cht` parsing, JSON persistence (`<saves_dir>/cheats/<safe_game_slug>.json`),
/// and applying cheats to the native emulation engine while respecting RA Hardcore locks.
class CheatsManager {
  /// Native FFI return code when RetroAchievements Hardcore Mode blocks cheats.
  static const int raHardcoreLockedCode = -4;

  static final CheatsManager instance = CheatsManager();

  final String? _savesDirOverride;
  final int Function() _cheatReset;
  final int Function(int index, bool enabled, String code) _cheatSet;

  CheatsManager({
    String? savesDirPath,
    int Function()? onCheatReset,
    int Function(int index, bool enabled, String code)? onCheatSet,
  })  : _savesDirOverride = savesDirPath,
        _cheatReset = onCheatReset ?? (() => NativeBridge.instance.cheatReset()),
        _cheatSet = onCheatSet ??
            ((int idx, bool en, String code) =>
                NativeBridge.instance.cheatSet(idx, en, code));

  /// Sanitizes a game identifier or title into a safe filename slug (no path traversal).
  static String safeGameSlug(String raw) {
    final normalized = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (normalized.isEmpty) return 'unknown_game';
    return normalized.length > 96 ? normalized.substring(0, 96) : normalized;
  }

  /// Parses standard Libretro `.cht` format (`cheats = N`, `cheat0_desc`, `cheat0_code`, `cheat0_enable`).
  static List<CheatEntry> parseChtContent(String raw) {
    final keyPattern = RegExp(
      r'^cheat(\d+)_(desc|code|enable)$',
      caseSensitive: false,
    );

    final descs = <int, String>{};
    final codes = <int, String>{};
    final enables = <int, bool>{};
    int? declaredCount;

    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) {
        continue;
      }
      final eqIdx = line.indexOf('=');
      if (eqIdx <= 0) continue;

      final key = line.substring(0, eqIdx).trim();
      final val = _unquoteChtValue(line.substring(eqIdx + 1).trim());

      if (key.toLowerCase() == 'cheats') {
        declaredCount = int.tryParse(val);
        continue;
      }

      final match = keyPattern.firstMatch(key);
      if (match == null) continue;

      final idx = int.tryParse(match.group(1)!);
      if (idx == null || idx < 0) continue;
      final field = match.group(2)!.toLowerCase();

      switch (field) {
        case 'desc':
          descs[idx] = val;
        case 'code':
          codes[idx] = val;
        case 'enable':
          enables[idx] = _parseChtBool(val);
      }
    }

    final discoveredIndices = <int>{
      ...descs.keys,
      ...codes.keys,
      ...enables.keys,
    }.toList()
      ..sort();

    final maxIndex = declaredCount != null && declaredCount > 0
        ? declaredCount
        : null;

    final entries = <CheatEntry>[];
    for (final idx in discoveredIndices) {
      if (maxIndex != null && idx >= maxIndex) continue;
      final code = (codes[idx] ?? '').trim();
      final desc = (descs[idx] ?? '').trim();
      if (code.isEmpty && desc.isEmpty) continue;
      entries.add(
        CheatEntry(
          index: idx,
          desc: desc.isEmpty ? 'Cheat ${idx + 1}' : desc,
          code: code,
          enabled: enables[idx] ?? false,
        ),
      );
    }

    return entries;
  }

  static String _unquoteChtValue(String value) {
    if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
      return value
          .substring(1, value.length - 1)
          .replaceAll(r'\"', '"')
          .replaceAll(r'\\', r'\');
    }
    return value;
  }

  static bool _parseChtBool(String value) {
    final lower = value.trim().toLowerCase();
    return lower == 'true' || lower == '1' || lower == 'yes' || lower == 'on';
  }

  Directory get _cheatsDirectory {
    final baseSaves = _savesDirOverride ?? NativeBridge.instance.savesDir;
    return Directory('$baseSaves${Platform.pathSeparator}cheats');
  }

  File cheatFileForGame(String gameSlug) {
    final slug = safeGameSlug(gameSlug);
    return File('${_cheatsDirectory.path}${Platform.pathSeparator}$slug.json');
  }

  /// Loads persisted cheats for [gameSlug] from `<saves_dir>/cheats/<safe_game_slug>.json`.
  Future<List<CheatEntry>> loadCheats(String gameSlug) async {
    if (kIsWeb && _savesDirOverride == null) {
      return const <CheatEntry>[];
    }
    try {
      final file = cheatFileForGame(gameSlug);
      if (!file.existsSync()) return const <CheatEntry>[];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const <CheatEntry>[];
      final decoded = jsonDecode(raw);
      final List<dynamic> list;
      if (decoded is List<dynamic>) {
        list = decoded;
      } else if (decoded is Map<String, dynamic> &&
          decoded['cheats'] is List<dynamic>) {
        list = decoded['cheats'] as List<dynamic>;
      } else {
        return const <CheatEntry>[];
      }
      return list
          .whereType<Map<String, dynamic>>()
          .map(CheatEntry.fromJson)
          .toList();
    } catch (_) {
      return const <CheatEntry>[];
    }
  }

  /// Saves [cheats] for [gameSlug] to `<saves_dir>/cheats/<safe_game_slug>.json`.
  Future<void> saveCheats(String gameSlug, List<CheatEntry> cheats) async {
    if (kIsWeb && _savesDirOverride == null) return;
    final dir = _cheatsDirectory;
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final normalized = <Map<String, dynamic>>[
      for (var i = 0; i < cheats.length; i++)
        cheats[i].copyWith(index: i).toJson(),
    ];
    final payload = <String, dynamic>{
      'version': 1,
      'cheats': normalized,
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(payload);
    await cheatFileForGame(gameSlug).writeAsString(encoded);
  }

  /// Imports a `.cht` file from [filePath], optionally merging with existing cheats, and saves.
  Future<List<CheatEntry>> importChtFile(
    String gameSlug,
    String filePath, {
    bool merge = true,
  }) async {
    final file = File(filePath);
    if (!file.existsSync()) {
      return loadCheats(gameSlug);
    }
    final content = await file.readAsString();
    final parsed = parseChtContent(content);
    final existing = merge ? await loadCheats(gameSlug) : const <CheatEntry>[];
    final combined = <CheatEntry>[
      ...existing,
      ...parsed,
    ];
    final reindexed = <CheatEntry>[
      for (var i = 0; i < combined.length; i++) combined[i].copyWith(index: i),
    ];
    await saveCheats(gameSlug, reindexed);
    return reindexed;
  }

  /// Resets native cheats and applies all entries in [cheats] via FFI.
  ///
  /// Returns `hardcoreLocked: true` immediately if the native engine returns `-4`
  /// (RetroAchievements Hardcore Mode active).
  ({bool hardcoreLocked, int appliedCount, int failedCount}) applyAll(
    List<CheatEntry> cheats,
  ) {
    final resetCode = _cheatReset();
    if (resetCode == raHardcoreLockedCode) {
      return (hardcoreLocked: true, appliedCount: 0, failedCount: 0);
    }

    var applied = 0;
    var failed = 0;
    for (var i = 0; i < cheats.length; i++) {
      final entry = cheats[i];
      final res = _cheatSet(i, entry.enabled, entry.code);
      if (res == raHardcoreLockedCode) {
        return (hardcoreLocked: true, appliedCount: applied, failedCount: failed);
      }
      if (res == 0) {
        applied++;
      } else {
        failed++;
      }
    }
    return (hardcoreLocked: false, appliedCount: applied, failedCount: failed);
  }
}
