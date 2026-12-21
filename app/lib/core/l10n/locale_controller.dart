import 'dart:convert';

import 'package:flutter/material.dart';

import '../bridge/native_bridge.dart';

/// Controls the active UI language (`system`, `pt`, or `en`) and persists it
/// inside `settings.json` under the `appLocale` key.
class LocaleController extends ChangeNotifier {
  static const String settingsKey = 'appLocale';
  static const String systemCode = 'system';
  static const String ptCode = 'pt';
  static const String enCode = 'en';

  static final LocaleController instance = LocaleController();

  final Future<String?> Function() _loadSettings;
  final Future<void> Function(String json) _saveSettings;

  String _localeCode = systemCode;
  bool _loaded = false;

  LocaleController({
    Future<String?> Function()? loadSettings,
    Future<void> Function(String json)? saveSettings,
    String initialLocaleCode = systemCode,
  })  : _loadSettings = loadSettings ?? NativeBridge.instance.loadSettingsJson,
        _saveSettings = saveSettings ?? NativeBridge.instance.saveSettingsJson,
        _localeCode = normalizeCode(initialLocaleCode);

  /// Current persisted locale code: `'system'`, `'pt'`, or `'en'`.
  String get localeCode => _localeCode;

  /// Whether [load] has completed at least once.
  bool get isLoaded => _loaded;

  /// Effective [Locale] for [MaterialApp.locale]. Returns `null` when set to
  /// `'system'` so Flutter resolves the device/OS locale automatically.
  Locale? get locale => switch (_localeCode) {
        ptCode => const Locale(ptCode),
        enCode => const Locale(enCode),
        _ => null,
      };

  /// Normalizes any locale tag (e.g. `'pt-BR'`, `'en_US'`, `'system'`) to one
  /// of `'system'`, `'pt'`, or `'en'`.
  static String normalizeCode(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized == ptCode || normalized.startsWith('pt_') || normalized.startsWith('pt-')) {
      return ptCode;
    }
    if (normalized == enCode || normalized.startsWith('en_') || normalized.startsWith('en-')) {
      return enCode;
    }
    return systemCode;
  }

  /// Loads `appLocale` from `settings.json`.
  Future<void> load() async {
    try {
      final raw = await _loadSettings();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final next = normalizeCode(decoded[settingsKey]?.toString());
          _loaded = true;
          if (next != _localeCode) {
            _localeCode = next;
            notifyListeners();
          }
          return;
        }
      }
    } catch (_) {
      // Ignore malformed settings and keep current locale.
    }
    _loaded = true;
  }

  /// Switches the active language immediately and persists `appLocale` into
  /// `settings.json` without overwriting other settings keys.
  Future<void> setLocaleCode(String code) async {
    final next = normalizeCode(code);
    final changed = next != _localeCode;
    _localeCode = next;
    _loaded = true;
    if (changed) {
      notifyListeners();
    }
    await _persist(next);
  }

  /// Convenience wrapper accepting a [Locale] (`null` maps to `'system'`).
  Future<void> setLocale(Locale? locale) =>
      setLocaleCode(locale?.languageCode ?? systemCode);

  Future<void> _persist(String code) async {
    Map<String, dynamic> existing = <String, dynamic>{};
    try {
      final raw = await _loadSettings();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          existing = Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}

    existing[settingsKey] = code;
    try {
      await _saveSettings(jsonEncode(existing));
    } catch (_) {
      // Persistence failure should not break instantaneous UI switching.
    }
  }
}
