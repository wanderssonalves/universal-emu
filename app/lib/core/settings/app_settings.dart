import 'dart:convert';

import '../bridge/native_bridge.dart';
import '../input/console_bindings.dart';

/// Canonical JSON keys used in `<data_root>/settings.json`.
abstract final class AppSettingsKeys {
  static const String romFolders = 'romFolders';
  static const String folderCounts = 'folderCounts';
  static const String standaloneExes = 'standaloneExes';
  static const String bindings = 'bindings';
  static const String consoleBindings = 'consoleBindings';
  static const String hideTouchWithGamepad = 'hideTouchWithGamepad';
  static const String autoHideTouchWithGamepad = 'autoHideTouchWithGamepad';
  static const String touchHapticsEnabled = 'touchHapticsEnabled';
  static const String autoSaveLoad = 'autoSaveLoad';
  static const String hwAccelN64Psp = 'hwAccelN64Psp';
  static const String coreResolutions = 'coreResolutions';
  static const String globalAspect = 'globalAspect';
  static const String globalFilter = 'globalFilter';
  static const String showBezel = 'showBezel';
  static const String masterVolume = 'masterVolume';
  static const String fastForwardSpeed = 'fastForwardSpeed';
  static const String audioLatencyMs = 'audioLatencyMs';
  static const String audioSampleRate = 'audioSampleRate';
  static const String vsyncEnabled = 'vsyncEnabled';
  static const String rewindEnabled = 'rewindEnabled';
  static const String hardwareAccel = 'hardwareAccel';
  static const String logLevel = 'logLevel';
  static const String appLocale = 'appLocale';
}

/// Typed, immutable representation of application-wide settings stored in
/// `<data_root>/settings.json`.
class AppSettings {
  static const Map<String, int> defaultCoreResolutions = <String, int>{
    'dolphin': 2,
    'ppsspp': 2,
    'citra': 2,
    'flycast': 2,
    'mupen64plus_next': 2,
  };

  final List<String> romFolders;
  final Map<String, int> folderCounts;
  final Map<String, String> standaloneExes;
  final Map<String, String> bindings;
  final Map<String, Map<String, String>> consoleBindings;
  final bool hideTouchWithGamepad;
  final bool touchHapticsEnabled;
  final bool autoSaveLoad;
  final bool hwAccelN64Psp;
  final Map<String, int> coreResolutions;
  final String globalAspect;
  final String globalFilter;
  final bool showBezel;
  final double masterVolume;
  final double fastForwardSpeed;
  final int audioLatencyMs;
  final int audioSampleRate;
  final bool vsyncEnabled;
  final bool rewindEnabled;
  final bool hardwareAccel;
  final String logLevel;
  final String? appLocale;

  const AppSettings({
    this.romFolders = const <String>[],
    this.folderCounts = const <String, int>{},
    this.standaloneExes = const <String, String>{},
    this.bindings = const <String, String>{},
    this.consoleBindings = const <String, Map<String, String>>{},
    this.hideTouchWithGamepad = true,
    this.touchHapticsEnabled = true,
    this.autoSaveLoad = true,
    this.hwAccelN64Psp = false,
    this.coreResolutions = defaultCoreResolutions,
    this.globalAspect = 'original',
    this.globalFilter = 'crisp',
    this.showBezel = true,
    this.masterVolume = 1.0,
    this.fastForwardSpeed = 2.0,
    this.audioLatencyMs = 64,
    this.audioSampleRate = 48000,
    this.vsyncEnabled = true,
    this.rewindEnabled = false,
    this.hardwareAccel = true,
    this.logLevel = 'info',
    this.appLocale,
  });

  /// Alias for [masterVolume] for player-facing consumers.
  double get playerVolume => masterVolume;

  /// Alias for [touchHapticsEnabled].
  bool get touchHaptics => touchHapticsEnabled;

  /// Alias for [appLocale] (`null` = system default).
  String? get locale => appLocale;

  static String normalizeAspect(String? raw) => switch (raw) {
        'widescreen' => 'widescreen',
        'pixel' || 'pixelPerfect' => 'pixelPerfect',
        _ => 'original',
      };

  static String normalizeFilter(String? raw) => switch (raw) {
        'crt' || 'crtScanlines' => 'crtScanlines',
        'lcd' || 'lcdGrid' => 'lcdGrid',
        _ => 'crisp',
      };

  factory AppSettings.fromJson(Map<String, dynamic> map) {
    final folders = (map[AppSettingsKeys.romFolders] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList(growable: false) ??
        const <String>[];

    final counts = <String, int>{};
    final rawCounts = map[AppSettingsKeys.folderCounts];
    if (rawCounts is Map) {
      rawCounts.forEach((k, v) {
        if (v is num) counts[k.toString()] = v.toInt();
      });
    }

    final standalones = <String, String>{};
    final rawStandalones = map[AppSettingsKeys.standaloneExes];
    if (rawStandalones is Map) {
      rawStandalones.forEach((k, v) {
        if (v != null) standalones[k.toString()] = v.toString();
      });
    }

    final savedBindings =
        ConsoleBindingsResolver.parseGlobalBindings(map[AppSettingsKeys.bindings]);
    final savedConsoleBindings = ConsoleBindingsResolver.parseConsoleBindings(
      map[AppSettingsKeys.consoleBindings],
    );

    final hideTouch = (map[AppSettingsKeys.autoHideTouchWithGamepad] as bool?) ??
        (map[AppSettingsKeys.hideTouchWithGamepad] as bool?) ??
        true;

    final mergedResolutions = Map<String, int>.from(defaultCoreResolutions);
    final savedRes = map[AppSettingsKeys.coreResolutions];
    if (savedRes is Map) {
      savedRes.forEach((k, v) {
        if (v is num) {
          mergedResolutions[k.toString()] = v.toInt().clamp(1, 3);
        }
      });
    }

    final rawLocale = (map[AppSettingsKeys.appLocale] as String?)?.trim();
    final appLocale =
        (rawLocale == null || rawLocale.isEmpty || rawLocale == 'system')
            ? null
            : rawLocale;

    return AppSettings(
      romFolders: List<String>.unmodifiable(folders),
      folderCounts: Map<String, int>.unmodifiable(counts),
      standaloneExes: Map<String, String>.unmodifiable(standalones),
      bindings: Map<String, String>.unmodifiable(savedBindings),
      consoleBindings: savedConsoleBindings,
      hideTouchWithGamepad: hideTouch,
      touchHapticsEnabled:
          (map[AppSettingsKeys.touchHapticsEnabled] as bool?) ?? true,
      autoSaveLoad: (map[AppSettingsKeys.autoSaveLoad] as bool?) ?? true,
      hwAccelN64Psp: (map[AppSettingsKeys.hwAccelN64Psp] as bool?) ?? false,
      coreResolutions: Map<String, int>.unmodifiable(mergedResolutions),
      globalAspect: normalizeAspect(map[AppSettingsKeys.globalAspect] as String?),
      globalFilter: normalizeFilter(map[AppSettingsKeys.globalFilter] as String?),
      showBezel: (map[AppSettingsKeys.showBezel] as bool?) ?? true,
      masterVolume:
          ((map[AppSettingsKeys.masterVolume] as num?)?.toDouble() ?? 1.0)
              .clamp(0.0, 1.0),
      fastForwardSpeed:
          ((map[AppSettingsKeys.fastForwardSpeed] as num?)?.toDouble() ?? 2.0)
              .clamp(1.5, 8.0),
      audioLatencyMs:
          (map[AppSettingsKeys.audioLatencyMs] as num?)?.toInt() ?? 64,
      audioSampleRate:
          (map[AppSettingsKeys.audioSampleRate] as num?)?.toInt() ?? 48000,
      vsyncEnabled: (map[AppSettingsKeys.vsyncEnabled] as bool?) ?? true,
      rewindEnabled: (map[AppSettingsKeys.rewindEnabled] as bool?) ?? false,
      hardwareAccel: (map[AppSettingsKeys.hardwareAccel] as bool?) ?? true,
      logLevel: (map[AppSettingsKeys.logLevel] as String?) ?? 'info',
      appLocale: appLocale,
    );
  }

  /// Decodes raw `settings.json` text into [AppSettings], falling back to
  /// defaults if null, empty, or malformed.
  static AppSettings decode(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) {
      return const AppSettings();
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
    } catch (_) {
      // Fall back to defaults on corrupt JSON.
    }
    return const AppSettings();
  }

  /// Serializes these settings to a JSON map compatible with `settings.json`.
  ///
  /// When [base] is provided, any unknown keys present in [base] (such as touch
  /// layout overrides or feature-specific keys) are preserved.
  Map<String, dynamic> toJson({Map<String, dynamic>? base}) {
    final out = base != null
        ? Map<String, dynamic>.from(base)
        : <String, dynamic>{};
    out.addAll(<String, dynamic>{
      AppSettingsKeys.romFolders: romFolders,
      AppSettingsKeys.folderCounts: folderCounts,
      AppSettingsKeys.standaloneExes: standaloneExes,
      if (bindings.isNotEmpty) AppSettingsKeys.bindings: bindings,
      if (consoleBindings.isNotEmpty)
        AppSettingsKeys.consoleBindings:
            ConsoleBindingsResolver.toJson(consoleBindings),
      AppSettingsKeys.hideTouchWithGamepad: hideTouchWithGamepad,
      AppSettingsKeys.autoHideTouchWithGamepad: hideTouchWithGamepad,
      AppSettingsKeys.touchHapticsEnabled: touchHapticsEnabled,
      AppSettingsKeys.autoSaveLoad: autoSaveLoad,
      AppSettingsKeys.hwAccelN64Psp: hwAccelN64Psp,
      AppSettingsKeys.coreResolutions: coreResolutions,
      AppSettingsKeys.globalAspect: globalAspect,
      AppSettingsKeys.globalFilter: globalFilter,
      AppSettingsKeys.showBezel: showBezel,
      AppSettingsKeys.masterVolume: masterVolume,
      AppSettingsKeys.fastForwardSpeed: fastForwardSpeed,
      AppSettingsKeys.audioLatencyMs: audioLatencyMs,
      AppSettingsKeys.audioSampleRate: audioSampleRate,
      AppSettingsKeys.vsyncEnabled: vsyncEnabled,
      AppSettingsKeys.rewindEnabled: rewindEnabled,
      AppSettingsKeys.hardwareAccel: hardwareAccel,
      AppSettingsKeys.logLevel: logLevel,
    });
    if (appLocale != null && appLocale!.isNotEmpty) {
      out[AppSettingsKeys.appLocale] = appLocale;
    } else {
      out.remove(AppSettingsKeys.appLocale);
    }
    return out;
  }

  String encode({Map<String, dynamic>? base}) =>
      jsonEncode(toJson(base: base));

  AppSettings copyWith({
    List<String>? romFolders,
    Map<String, int>? folderCounts,
    Map<String, String>? standaloneExes,
    Map<String, String>? bindings,
    Map<String, Map<String, String>>? consoleBindings,
    bool? hideTouchWithGamepad,
    bool? touchHapticsEnabled,
    bool? autoSaveLoad,
    bool? hwAccelN64Psp,
    Map<String, int>? coreResolutions,
    String? globalAspect,
    String? globalFilter,
    bool? showBezel,
    double? masterVolume,
    double? fastForwardSpeed,
    int? audioLatencyMs,
    int? audioSampleRate,
    bool? vsyncEnabled,
    bool? rewindEnabled,
    bool? hardwareAccel,
    String? logLevel,
    String? appLocale,
    bool clearAppLocale = false,
  }) {
    return AppSettings(
      romFolders: romFolders ?? this.romFolders,
      folderCounts: folderCounts ?? this.folderCounts,
      standaloneExes: standaloneExes ?? this.standaloneExes,
      bindings: bindings ?? this.bindings,
      consoleBindings: consoleBindings ?? this.consoleBindings,
      hideTouchWithGamepad: hideTouchWithGamepad ?? this.hideTouchWithGamepad,
      touchHapticsEnabled: touchHapticsEnabled ?? this.touchHapticsEnabled,
      autoSaveLoad: autoSaveLoad ?? this.autoSaveLoad,
      hwAccelN64Psp: hwAccelN64Psp ?? this.hwAccelN64Psp,
      coreResolutions: coreResolutions ?? this.coreResolutions,
      globalAspect: globalAspect != null
          ? normalizeAspect(globalAspect)
          : this.globalAspect,
      globalFilter: globalFilter != null
          ? normalizeFilter(globalFilter)
          : this.globalFilter,
      showBezel: showBezel ?? this.showBezel,
      masterVolume: (masterVolume ?? this.masterVolume).clamp(0.0, 1.0),
      fastForwardSpeed:
          (fastForwardSpeed ?? this.fastForwardSpeed).clamp(1.5, 8.0),
      audioLatencyMs: audioLatencyMs ?? this.audioLatencyMs,
      audioSampleRate: audioSampleRate ?? this.audioSampleRate,
      vsyncEnabled: vsyncEnabled ?? this.vsyncEnabled,
      rewindEnabled: rewindEnabled ?? this.rewindEnabled,
      hardwareAccel: hardwareAccel ?? this.hardwareAccel,
      logLevel: logLevel ?? this.logLevel,
      appLocale: clearAppLocale ? null : (appLocale ?? this.appLocale),
    );
  }
}

/// Typed repository for reading and persisting [AppSettings] in `settings.json`
/// while preserving any extra/feature-owned JSON keys.
class AppSettingsRepository {
  static final AppSettingsRepository instance = AppSettingsRepository();

  final Future<String?> Function() _loadRaw;
  final Future<void> Function(String json) _saveRaw;

  AppSettingsRepository({
    Future<String?> Function()? loadRaw,
    Future<void> Function(String json)? saveRaw,
  })  : _loadRaw = loadRaw ?? NativeBridge.instance.loadSettingsJson,
        _saveRaw = saveRaw ?? NativeBridge.instance.saveSettingsJson;

  Future<Map<String, dynamic>> _readExistingMap() async {
    try {
      final raw = await _loadRaw();
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {
      // Start with an empty base map if unreadable or corrupt.
    }
    return <String, dynamic>{};
  }

  Future<AppSettings> load() async {
    final map = await _readExistingMap();
    if (map.isEmpty) return const AppSettings();
    return AppSettings.fromJson(map);
  }

  Future<void> save(AppSettings settings) async {
    final existing = await _readExistingMap();
    await _saveRaw(settings.encode(base: existing));
  }

  Future<AppSettings> update(
    AppSettings Function(AppSettings current) transform,
  ) async {
    final existing = await _readExistingMap();
    final current =
        existing.isEmpty ? const AppSettings() : AppSettings.fromJson(existing);
    final updated = transform(current);
    await _saveRaw(updated.encode(base: existing));
    return updated;
  }
}
