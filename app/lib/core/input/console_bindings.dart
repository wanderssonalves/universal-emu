/// Per-console input binding profiles and fallback resolver.
///
/// Resolution order for every button:
/// 1. Per-console override (`consoleBindings[coreId][button]`)
/// 2. Global user binding (`globalBindings[button]`)
/// 3. Built-in default (`defaults[button]`)
class ConsoleBindingsResolver {
  ConsoleBindingsResolver._();

  /// Sentinel profile ID representing global (non-console-specific) bindings.
  static const String globalProfileId = 'global';

  /// Supported profile entries for the Settings -> Controls profile selector.
  static const List<({String coreId, String label})> supportedProfiles = [
    (coreId: globalProfileId, label: 'Global'),
    (coreId: 'mupen64plus_next', label: 'N64 (mupen64plus_next)'),
    (coreId: 'genesis_plus_gx', label: 'Mega Drive (genesis_plus_gx)'),
    (coreId: 'mgba', label: 'GBA (mgba)'),
    (coreId: 'pcsx_rearmed', label: 'PS1 (pcsx_rearmed)'),
    (coreId: 'snes9x', label: 'SNES (snes9x)'),
    (coreId: 'melonds', label: 'NDS (melonds)'),
    (coreId: 'ppsspp', label: 'PSP (ppsspp)'),
    (coreId: 'citra', label: '3DS (citra)'),
  ];

  /// Resolves the effective button mapping for [coreId] using the priority:
  /// `consoleBindings[coreId]` -> `globalBindings` -> `defaults`.
  static Map<String, String> resolve({
    required String coreId,
    required Map<String, String> globalBindings,
    required Map<String, Map<String, String>> consoleBindings,
    required Map<String, String> defaults,
  }) {
    final normalizedCore = coreId.trim();
    Map<String, String>? consoleOverrides;
    if (normalizedCore.isNotEmpty && normalizedCore != globalProfileId) {
      consoleOverrides = consoleBindings[normalizedCore] ??
          consoleBindings[normalizedCore.toLowerCase()];
    }

    final allKeys = <String>{
      ...defaults.keys,
      ...globalBindings.keys,
      if (consoleOverrides != null) ...consoleOverrides.keys,
    };

    final resolved = <String, String>{};
    for (final key in allKeys) {
      final consoleVal = consoleOverrides?[key]?.trim();
      if (consoleVal != null && consoleVal.isNotEmpty) {
        resolved[key] = consoleVal;
        continue;
      }
      final globalVal = globalBindings[key]?.trim();
      if (globalVal != null && globalVal.isNotEmpty) {
        resolved[key] = globalVal;
        continue;
      }
      final defaultVal = defaults[key]?.trim();
      if (defaultVal != null && defaultVal.isNotEmpty) {
        resolved[key] = defaultVal;
      }
    }
    return resolved;
  }

  /// Parses `bindings` from a decoded `settings.json` map.
  static Map<String, String> parseGlobalBindings(Object? raw) {
    if (raw is! Map) return <String, String>{};
    final result = <String, String>{};
    raw.forEach((key, value) {
      final k = key.toString().trim();
      final v = value?.toString().trim() ?? '';
      if (k.isNotEmpty && v.isNotEmpty) {
        result[k] = v;
      }
    });
    return result;
  }

  /// Parses `consoleBindings` (`Map<String, Map<String, String>>`) from a
  /// decoded `settings.json` map.
  static Map<String, Map<String, String>> parseConsoleBindings(Object? raw) {
    if (raw is! Map) return <String, Map<String, String>>{};
    final result = <String, Map<String, String>>{};
    raw.forEach((coreKey, bindingMap) {
      final coreId = coreKey.toString().trim();
      if (coreId.isEmpty || coreId == globalProfileId || bindingMap is! Map) {
        return;
      }
      final parsed = <String, String>{};
      bindingMap.forEach((buttonKey, value) {
        final btn = buttonKey.toString().trim();
        final val = value?.toString().trim() ?? '';
        if (btn.isNotEmpty && val.isNotEmpty) {
          parsed[btn] = val;
        }
      });
      if (parsed.isNotEmpty) {
        result[coreId] = parsed;
      }
    });
    return result;
  }

  /// Converts [consoleBindings] into a clean JSON-encodable map, omitting any
  /// empty profiles or blank entries.
  static Map<String, Map<String, String>> toJson(
    Map<String, Map<String, String>> consoleBindings,
  ) {
    final out = <String, Map<String, String>>{};
    consoleBindings.forEach((coreId, overrides) {
      final cleanCore = coreId.trim();
      if (cleanCore.isEmpty || cleanCore == globalProfileId) return;
      final cleanOverrides = <String, String>{};
      overrides.forEach((btn, val) {
        final cleanBtn = btn.trim();
        final cleanVal = val.trim();
        if (cleanBtn.isNotEmpty && cleanVal.isNotEmpty) {
          cleanOverrides[cleanBtn] = cleanVal;
        }
      });
      if (cleanOverrides.isNotEmpty) {
        out[cleanCore] = cleanOverrides;
      }
    });
    return out;
  }

  /// Computes only the button entries in [edited] that differ from the
  /// baseline (`globalBindings` -> `defaults`).
  static Map<String, String> computeOverrides({
    required Map<String, String> edited,
    required Map<String, String> globalBindings,
    required Map<String, String> defaults,
  }) {
    final baseline = resolve(
      coreId: globalProfileId,
      globalBindings: globalBindings,
      consoleBindings: const <String, Map<String, String>>{},
      defaults: defaults,
    );
    final overrides = <String, String>{};
    edited.forEach((key, value) {
      final cleanVal = value.trim();
      if (cleanVal.isEmpty) return;
      if (baseline[key] != cleanVal) {
        overrides[key] = cleanVal;
      }
    });
    return overrides;
  }

  /// Returns `true` if [coreId] currently has at least one override stored in
  /// [consoleBindings].
  static bool hasOverrides(
    Map<String, Map<String, String>> consoleBindings,
    String coreId,
  ) {
    final normalized = coreId.trim();
    if (normalized.isEmpty || normalized == globalProfileId) return false;
    final overrides = consoleBindings[normalized];
    return overrides != null && overrides.isNotEmpty;
  }

  /// Returns a copy of [consoleBindings] with all overrides for [coreId]
  /// removed, restoring that console to the global profile.
  static Map<String, Map<String, String>> clearOverrides(
    Map<String, Map<String, String>> consoleBindings,
    String coreId,
  ) {
    final next = <String, Map<String, String>>{
      for (final entry in consoleBindings.entries)
        entry.key: Map<String, String>.from(entry.value),
    };
    next.remove(coreId.trim());
    return next;
  }
}
