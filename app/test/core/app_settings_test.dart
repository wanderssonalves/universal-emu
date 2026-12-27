import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/settings/app_settings.dart';

void main() {
  group('AppSettings', () {
    test('returns sane defaults when decoding null, empty, or malformed JSON', () {
      for (final raw in [null, '', '   ', '{not-json']) {
        final s = AppSettings.decode(raw);
        expect(s.globalAspect, 'original');
        expect(s.globalFilter, 'crisp');
        expect(s.playerVolume, 1.0);
        expect(s.autoSaveLoad, isTrue);
        expect(s.touchHaptics, isTrue);
        expect(s.locale, isNull);
        expect(s.coreResolutions['dolphin'], 2);
      }
    });

    test('normalizes legacy aspect/filter names and clamps numeric values', () {
      final s = AppSettings.fromJson(<String, dynamic>{
        'globalAspect': 'pixel',
        'globalFilter': 'crt',
        'masterVolume': 2.5,
        'fastForwardSpeed': 0.5,
        'autoSaveLoad': false,
        'touchHapticsEnabled': false,
        'appLocale': 'pt',
        'coreResolutions': {'dolphin': 9, 'ppsspp': 0},
      });
      expect(s.globalAspect, 'pixelPerfect');
      expect(s.globalFilter, 'crtScanlines');
      expect(s.playerVolume, 1.0);
      expect(s.fastForwardSpeed, 1.5);
      expect(s.autoSaveLoad, isFalse);
      expect(s.touchHaptics, isFalse);
      expect(s.locale, 'pt');
      expect(s.coreResolutions['dolphin'], 3);
      expect(s.coreResolutions['ppsspp'], 1);
    });

    test('repository preserves unknown keys in settings.json on save/update', () async {
      String? storage = jsonEncode(<String, dynamic>{
        'customTouchLayout': {'a': 1},
        'globalAspect': 'original',
        'autoSaveLoad': true,
      });

      final repo = AppSettingsRepository(
        loadRaw: () async => storage,
        saveRaw: (json) async => storage = json,
      );

      final updated = await repo.update(
        (s) => s.copyWith(
          globalAspect: 'widescreen',
          globalFilter: 'lcd',
          masterVolume: 0.75,
          autoSaveLoad: false,
          appLocale: 'en',
        ),
      );

      expect(updated.globalAspect, 'widescreen');
      expect(updated.globalFilter, 'lcdGrid');
      expect(updated.playerVolume, 0.75);
      expect(updated.autoSaveLoad, isFalse);
      expect(updated.locale, 'en');

      final rawMap = jsonDecode(storage!) as Map<String, dynamic>;
      expect(rawMap['customTouchLayout'], {'a': 1});
      expect(rawMap['globalAspect'], 'widescreen');
      expect(rawMap['globalFilter'], 'lcdGrid');
      expect(rawMap['masterVolume'], 0.75);
      expect(rawMap['autoSaveLoad'], isFalse);
      expect(rawMap['appLocale'], 'en');
    });
  });
}
