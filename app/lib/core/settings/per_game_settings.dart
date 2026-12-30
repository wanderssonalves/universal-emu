import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../bridge/native_bridge.dart';

/// Per-game (or per-console profile) configuration overrides.
///
/// Any `null` scalar field inherits from the next precedence layer
/// (Game Override -> Console Profile -> Global).
class PerGameOverride {
  final String? preferredCoreId;
  final String? aspectMode;
  final String? shaderPreset;
  final bool? rewindEnabled;
  final String? dualScreenLayout;
  final bool? dualScreenSwapped;
  final double? dualScreenPrimaryRatio;
  final String? performanceProfile;
  final Map<String, String> coreOptionsOverrides;

  const PerGameOverride({
    this.preferredCoreId,
    this.aspectMode,
    this.shaderPreset,
    this.rewindEnabled,
    this.dualScreenLayout,
    this.dualScreenSwapped,
    this.dualScreenPrimaryRatio,
    this.performanceProfile,
    this.coreOptionsOverrides = const <String, String>{},
  });

  bool get isEmpty =>
      (preferredCoreId == null || preferredCoreId!.isEmpty) &&
      (aspectMode == null || aspectMode!.isEmpty) &&
      (shaderPreset == null || shaderPreset!.isEmpty) &&
      rewindEnabled == null &&
      (dualScreenLayout == null || dualScreenLayout!.isEmpty) &&
      dualScreenSwapped == null &&
      dualScreenPrimaryRatio == null &&
      (performanceProfile == null || performanceProfile!.isEmpty) &&
      coreOptionsOverrides.isEmpty;

  bool get hasOverrides => !isEmpty;

  PerGameOverride copyWith({
    String? preferredCoreId,
    bool clearPreferredCoreId = false,
    String? aspectMode,
    bool clearAspectMode = false,
    String? shaderPreset,
    bool clearShaderPreset = false,
    bool? rewindEnabled,
    bool clearRewindEnabled = false,
    String? dualScreenLayout,
    bool clearDualScreenLayout = false,
    bool? dualScreenSwapped,
    bool clearDualScreenSwapped = false,
    double? dualScreenPrimaryRatio,
    bool clearDualScreenPrimaryRatio = false,
    String? performanceProfile,
    bool clearPerformanceProfile = false,
    Map<String, String>? coreOptionsOverrides,
  }) {
    return PerGameOverride(
      preferredCoreId:
          clearPreferredCoreId ? null : (preferredCoreId ?? this.preferredCoreId),
      aspectMode: clearAspectMode ? null : (aspectMode ?? this.aspectMode),
      shaderPreset:
          clearShaderPreset ? null : (shaderPreset ?? this.shaderPreset),
      rewindEnabled:
          clearRewindEnabled ? null : (rewindEnabled ?? this.rewindEnabled),
      dualScreenLayout: clearDualScreenLayout
          ? null
          : (dualScreenLayout ?? this.dualScreenLayout),
      dualScreenSwapped: clearDualScreenSwapped
          ? null
          : (dualScreenSwapped ?? this.dualScreenSwapped),
      dualScreenPrimaryRatio: clearDualScreenPrimaryRatio
          ? null
          : (dualScreenPrimaryRatio ?? this.dualScreenPrimaryRatio),
      performanceProfile: clearPerformanceProfile
          ? null
          : (performanceProfile ?? this.performanceProfile),
      coreOptionsOverrides: coreOptionsOverrides != null
          ? Map<String, String>.unmodifiable(coreOptionsOverrides)
          : this.coreOptionsOverrides,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (preferredCoreId != null && preferredCoreId!.isNotEmpty) {
      map['preferredCoreId'] = preferredCoreId;
    }
    if (aspectMode != null && aspectMode!.isNotEmpty) {
      map['aspectMode'] = aspectMode;
    }
    if (shaderPreset != null && shaderPreset!.isNotEmpty) {
      map['shaderPreset'] = shaderPreset;
    }
    if (rewindEnabled != null) {
      map['rewindEnabled'] = rewindEnabled;
    }
    if (dualScreenLayout != null && dualScreenLayout!.isNotEmpty) {
      map['dualScreenLayout'] = dualScreenLayout;
    }
    if (dualScreenSwapped != null) {
      map['dualScreenSwapped'] = dualScreenSwapped;
    }
    if (dualScreenPrimaryRatio != null) {
      map['dualScreenPrimaryRatio'] = dualScreenPrimaryRatio;
    }
    if (performanceProfile != null && performanceProfile!.isNotEmpty) {
      map['performanceProfile'] = performanceProfile;
    }
    if (coreOptionsOverrides.isNotEmpty) {
      map['coreOptionsOverrides'] = Map<String, String>.from(
        coreOptionsOverrides,
      );
    }
    return map;
  }

  factory PerGameOverride.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['coreOptionsOverrides'];
    final opts = <String, String>{};
    if (rawOpts is Map) {
      rawOpts.forEach((dynamic k, dynamic v) {
        final key = k.toString().trim();
        if (key.isNotEmpty && v != null) {
          opts[key] = v.toString();
        }
      });
    }
    String? nonEmptyStr(dynamic value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final rawRatio = json['dualScreenPrimaryRatio'];
    final parsedRatio =
        rawRatio is num ? rawRatio.toDouble().clamp(0.55, 0.80) : null;

    return PerGameOverride(
      preferredCoreId: nonEmptyStr(json['preferredCoreId']),
      aspectMode: nonEmptyStr(json['aspectMode']),
      shaderPreset: nonEmptyStr(json['shaderPreset']),
      rewindEnabled: json['rewindEnabled'] is bool
          ? json['rewindEnabled'] as bool
          : null,
      dualScreenLayout: nonEmptyStr(json['dualScreenLayout']),
      dualScreenSwapped: json['dualScreenSwapped'] is bool
          ? json['dualScreenSwapped'] as bool
          : null,
      dualScreenPrimaryRatio: parsedRatio,
      performanceProfile: nonEmptyStr(json['performanceProfile']),
      coreOptionsOverrides: Map<String, String>.unmodifiable(opts),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PerGameOverride &&
        other.preferredCoreId == preferredCoreId &&
        other.aspectMode == aspectMode &&
        other.shaderPreset == shaderPreset &&
        other.rewindEnabled == rewindEnabled &&
        other.dualScreenLayout == dualScreenLayout &&
        other.dualScreenSwapped == dualScreenSwapped &&
        other.dualScreenPrimaryRatio == dualScreenPrimaryRatio &&
        other.performanceProfile == performanceProfile &&
        mapEquals(other.coreOptionsOverrides, coreOptionsOverrides);
  }

  @override
  int get hashCode => Object.hash(
        preferredCoreId,
        aspectMode,
        shaderPreset,
        rewindEnabled,
        dualScreenLayout,
        dualScreenSwapped,
        dualScreenPrimaryRatio,
        Object.hashAllUnordered(
          coreOptionsOverrides.entries
              .map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

/// Final resolved settings after applying strict precedence:
/// **Game Override -> Console Profile -> Global**.
class EffectiveGameSettings {
  final String? preferredCoreId;
  final String aspectMode;
  final String shaderPreset;
  final bool rewindEnabled;
  final Map<String, String> coreOptions;
  final bool hasGameOverride;

  const EffectiveGameSettings({
    this.preferredCoreId,
    this.aspectMode = 'original',
    this.shaderPreset = 'none',
    this.rewindEnabled = false,
    this.coreOptions = const <String, String>{},
    this.hasGameOverride = false,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EffectiveGameSettings &&
        other.preferredCoreId == preferredCoreId &&
        other.aspectMode == aspectMode &&
        other.shaderPreset == shaderPreset &&
        other.rewindEnabled == rewindEnabled &&
        other.hasGameOverride == hasGameOverride &&
        mapEquals(other.coreOptions, coreOptions);
  }

  @override
  int get hashCode => Object.hash(
        preferredCoreId,
        aspectMode,
        shaderPreset,
        rewindEnabled,
        hasGameOverride,
        Object.hashAllUnordered(
          coreOptions.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

/// Persistent store for per-game overrides stored at `<data_root>/per_game_settings.json`.
class PerGameSettingsStore extends ChangeNotifier {
  static const String fileName = 'per_game_settings.json';
  static const int schemaVersion = 1;

  static final PerGameSettingsStore instance = PerGameSettingsStore();

  final String? _dataRootOverride;
  final Map<String, PerGameOverride> _overrides = <String, PerGameOverride>{};
  bool _loaded = false;

  PerGameSettingsStore({String? dataRootPath})
      : _dataRootOverride = dataRootPath;

  bool get isLoaded => _loaded;

  Map<String, PerGameOverride> get allOverrides =>
      Map<String, PerGameOverride>.unmodifiable(_overrides);

  File get _storageFile {
    final root = _dataRootOverride ?? NativeBridge.instance.dataRootDir;
    return File('$root${Platform.pathSeparator}$fileName');
  }

  /// Loads `<data_root>/per_game_settings.json` into memory.
  Future<void> load() async {
    _overrides.clear();
    try {
      String? raw;
      if (_dataRootOverride != null) {
        final file = _storageFile;
        if (file.existsSync()) {
          raw = await file.readAsString();
        }
      } else if (!kIsWeb) {
        raw = await NativeBridge.instance.loadPerGameSettingsJson();
      }
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final gamesMap = decoded['games'] is Map<String, dynamic>
              ? decoded['games'] as Map<String, dynamic>
              : decoded;
          gamesMap.forEach((String gameId, dynamic value) {
            if (gameId == 'version' || value is! Map<String, dynamic>) return;
            final entry = PerGameOverride.fromJson(value);
            if (entry.hasOverrides) {
              _overrides[gameId] = entry;
            }
          });
        }
      }
    } catch (_) {
      // Ignore corrupt/unreadable JSON and start with clean overrides.
    }
    _loaded = true;
    notifyListeners();
  }

  /// Persists the current per-game overrides to `<data_root>/per_game_settings.json`.
  Future<void> save() async {
    final payload = <String, dynamic>{
      'version': schemaVersion,
      'games': <String, dynamic>{
        for (final entry in _overrides.entries)
          if (entry.value.hasOverrides) entry.key: entry.value.toJson(),
      },
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(payload);
    if (_dataRootOverride != null) {
      final file = _storageFile;
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      await file.writeAsString(encoded);
    } else if (!kIsWeb) {
      await NativeBridge.instance.savePerGameSettingsJson(encoded);
    }
  }

  PerGameOverride? getOverride(String gameId) => _overrides[gameId];

  bool hasOverride(String gameId) => _overrides[gameId]?.hasOverrides ?? false;

  /// Sets (or clears when [override.isEmpty]) the override for [gameId] and saves to disk.
  Future<void> setOverride(String gameId, PerGameOverride override) async {
    if (override.isEmpty) {
      _overrides.remove(gameId);
    } else {
      _overrides[gameId] = override;
    }
    notifyListeners();
    await save();
  }

  /// Updates a single core option override for [gameId] and persists it.
  Future<void> setCoreOptionOverride(
    String gameId,
    String key,
    String value,
  ) async {
    final current = _overrides[gameId] ?? const PerGameOverride();
    final updatedOpts = Map<String, String>.from(current.coreOptionsOverrides)
      ..[key] = value;
    await setOverride(
      gameId,
      current.copyWith(coreOptionsOverrides: updatedOpts),
    );
  }

  /// Removes all overrides for [gameId] and persists the change.
  Future<void> clearOverride(String gameId) async {
    final removed = _overrides.remove(gameId);
    if (removed != null) {
      notifyListeners();
    }
    await save();
  }

  /// Resolves effective settings strictly in order:
  /// **Game Override -> Console Profile -> Global**.
  static EffectiveGameSettings resolveEffective({
    PerGameOverride? gameOverride,
    PerGameOverride? consoleProfile,
    required EffectiveGameSettings global,
  }) {
    final mergedCoreOptions = <String, String>{
      ...global.coreOptions,
      if (consoleProfile != null) ...consoleProfile.coreOptionsOverrides,
      if (gameOverride != null) ...gameOverride.coreOptionsOverrides,
    };

    String? pickNonEmpty(String? first, String? second, String? third) {
      if (first != null && first.isNotEmpty) return first;
      if (second != null && second.isNotEmpty) return second;
      return third;
    }

    return EffectiveGameSettings(
      preferredCoreId: pickNonEmpty(
        gameOverride?.preferredCoreId,
        consoleProfile?.preferredCoreId,
        global.preferredCoreId,
      ),
      aspectMode: pickNonEmpty(
            gameOverride?.aspectMode,
            consoleProfile?.aspectMode,
            global.aspectMode,
          ) ??
          global.aspectMode,
      shaderPreset: pickNonEmpty(
            gameOverride?.shaderPreset,
            consoleProfile?.shaderPreset,
            global.shaderPreset,
          ) ??
          global.shaderPreset,
      rewindEnabled: gameOverride?.rewindEnabled ??
          consoleProfile?.rewindEnabled ??
          global.rewindEnabled,
      coreOptions: Map<String, String>.unmodifiable(mergedCoreOptions),
      hasGameOverride: gameOverride != null && gameOverride.hasOverrides,
    );
  }

  /// Convenience wrapper resolving effective settings for a stored [gameId].
  EffectiveGameSettings resolveEffectiveForGame(
    String gameId, {
    PerGameOverride? consoleProfile,
    required EffectiveGameSettings global,
  }) {
    return resolveEffective(
      gameOverride: _overrides[gameId],
      consoleProfile: consoleProfile,
      global: global,
    );
  }
}
