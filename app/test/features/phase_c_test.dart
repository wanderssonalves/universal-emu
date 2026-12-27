import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/settings/per_game_settings.dart';
import 'package:universal_emu/features/player/cheats_manager.dart';

void main() {
  group('PerGameSettingsStore', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ue_phase_c_settings_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('save and load round-trip persists all override fields', () async {
      final store = PerGameSettingsStore(dataRootPath: tempDir.path);
      await store.load();
      expect(store.allOverrides, isEmpty);

      const override = PerGameOverride(
        preferredCoreId: 'mgba',
        aspectMode: 'pixelPerfect',
        shaderPreset: 'lcdGrid',
        rewindEnabled: true,
        coreOptionsOverrides: <String, String>{
          'mgba_skip_bios': 'ON',
          'mgba_solar_sensor_level': '5',
        },
      );

      await store.setOverride('gba_pokemon_emerald', override);
      expect(store.hasOverride('gba_pokemon_emerald'), isTrue);

      final reloaded = PerGameSettingsStore(dataRootPath: tempDir.path);
      await reloaded.load();
      final loaded = reloaded.getOverride('gba_pokemon_emerald');

      expect(loaded, isNotNull);
      expect(loaded, equals(override));
      expect(loaded!.preferredCoreId, 'mgba');
      expect(loaded.aspectMode, 'pixelPerfect');
      expect(loaded.shaderPreset, 'lcdGrid');
      expect(loaded.rewindEnabled, isTrue);
      expect(loaded.coreOptionsOverrides['mgba_skip_bios'], 'ON');
      expect(loaded.coreOptionsOverrides['mgba_solar_sensor_level'], '5');
    });

    test('resolveEffective enforces Game Override -> Console Profile -> Global',
        () {
      const global = EffectiveGameSettings(
        preferredCoreId: 'snes9x',
        aspectMode: 'original',
        shaderPreset: 'none',
        rewindEnabled: false,
        coreOptions: <String, String>{
          'audio_interp': 'gaussian',
          'frameskip': '0',
          'overclock': 'none',
        },
      );

      const consoleProfile = PerGameOverride(
        preferredCoreId: 'bsnes',
        aspectMode: 'widescreen',
        shaderPreset: 'crt',
        rewindEnabled: true,
        coreOptionsOverrides: <String, String>{
          'frameskip': '1',
          'overclock': 'light',
        },
      );

      const gameOverride = PerGameOverride(
        aspectMode: 'pixelPerfect',
        rewindEnabled: false,
        coreOptionsOverrides: <String, String>{
          'overclock': 'high',
          'game_specific_opt': 'enabled',
        },
      );

      // All three layers active: Game wins over Console, Console wins over Global.
      final resolved = PerGameSettingsStore.resolveEffective(
        gameOverride: gameOverride,
        consoleProfile: consoleProfile,
        global: global,
      );

      expect(resolved.preferredCoreId, 'bsnes'); // from Console Profile
      expect(resolved.aspectMode, 'pixelPerfect'); // from Game Override
      expect(resolved.shaderPreset, 'crt'); // from Console Profile
      expect(resolved.rewindEnabled, isFalse); // from Game Override
      expect(resolved.hasGameOverride, isTrue);
      expect(resolved.coreOptions, <String, String>{
        'audio_interp': 'gaussian', // Global
        'frameskip': '1', // Console Profile
        'overclock': 'high', // Game Override
        'game_specific_opt': 'enabled', // Game Override
      });

      // Without Game Override: Console Profile -> Global.
      final consoleResolved = PerGameSettingsStore.resolveEffective(
        consoleProfile: consoleProfile,
        global: global,
      );
      expect(consoleResolved.preferredCoreId, 'bsnes');
      expect(consoleResolved.aspectMode, 'widescreen');
      expect(consoleResolved.shaderPreset, 'crt');
      expect(consoleResolved.rewindEnabled, isTrue);
      expect(consoleResolved.hasGameOverride, isFalse);

      // Without Game Override or Console Profile: pure Global.
      final globalResolved = PerGameSettingsStore.resolveEffective(
        global: global,
      );
      expect(globalResolved, equals(global));
    });

    test('clearOverride removes persisted override and falls back cleanly',
        () async {
      final store = PerGameSettingsStore(dataRootPath: tempDir.path);
      await store.setOverride(
        'ps1_castlevania',
        const PerGameOverride(
          aspectMode: 'widescreen',
          shaderPreset: 'crt',
          rewindEnabled: true,
        ),
      );
      expect(store.hasOverride('ps1_castlevania'), isTrue);

      await store.clearOverride('ps1_castlevania');
      expect(store.hasOverride('ps1_castlevania'), isFalse);
      expect(store.getOverride('ps1_castlevania'), isNull);

      final reloaded = PerGameSettingsStore(dataRootPath: tempDir.path);
      await reloaded.load();
      expect(reloaded.getOverride('ps1_castlevania'), isNull);

      const global = EffectiveGameSettings(
        aspectMode: 'original',
        shaderPreset: 'none',
        rewindEnabled: false,
      );
      final effective = reloaded.resolveEffectiveForGame(
        'ps1_castlevania',
        global: global,
      );
      expect(effective.aspectMode, 'original');
      expect(effective.shaderPreset, 'none');
      expect(effective.rewindEnabled, isFalse);
      expect(effective.hasGameOverride, isFalse);
    });
  });

  group('CheatsManager', () {
    late Directory tempSavesDir;

    setUp(() async {
      tempSavesDir = await Directory.systemTemp.createTemp('ue_phase_c_cheats_');
    });

    tearDown(() async {
      if (tempSavesDir.existsSync()) {
        await tempSavesDir.delete(recursive: true);
      }
    });

    test('parseChtContent parses standard Libretro .cht format', () {
      const rawCht = '''
# Sample Libretro .cht file
cheats = 3

cheat0_desc = "Infinite Lives"
cheat0_code = "7E0DBE09"
cheat0_enable = true

cheat1_desc = "Max HP \\"God Mode\\""
cheat1_code = "7E0F3499+7E0F3599"
cheat1_enable = false

cheat2_code = "00AABB:FF"
cheat2_enable = 1
''';

      final entries = CheatsManager.parseChtContent(rawCht);
      expect(entries, hasLength(3));

      expect(entries[0].index, 0);
      expect(entries[0].desc, 'Infinite Lives');
      expect(entries[0].code, '7E0DBE09');
      expect(entries[0].enabled, isTrue);

      expect(entries[1].index, 1);
      expect(entries[1].desc, 'Max HP "God Mode"');
      expect(entries[1].code, '7E0F3499+7E0F3599');
      expect(entries[1].enabled, isFalse);

      expect(entries[2].index, 2);
      expect(entries[2].desc, 'Cheat 3');
      expect(entries[2].code, '00AABB:FF');
      expect(entries[2].enabled, isTrue);
    });

    test('JSON persistence round-trip and safe slug sanitization', () async {
      final manager = CheatsManager(savesDirPath: tempSavesDir.path);
      final slug = CheatsManager.safeGameSlug('../../Super Mario World (USA)!');
      expect(slug, 'super_mario_world_usa');
      expect(slug.contains('..'), isFalse);
      expect(slug.contains('/'), isFalse);

      const cheats = <CheatEntry>[
        CheatEntry(
          index: 0,
          desc: 'Infinite Coins',
          code: '7E0DBF63',
          enabled: true,
        ),
        CheatEntry(
          index: 1,
          desc: 'Moon Jump',
          code: '7E007D80',
          enabled: false,
        ),
      ];

      await manager.saveCheats('Super Mario World (USA)', cheats);
      final file = manager.cheatFileForGame('Super Mario World (USA)');
      expect(file.existsSync(), isTrue);

      final loaded = await manager.loadCheats('Super Mario World (USA)');
      expect(loaded, equals(cheats));
    });

    test('applyAll reports hardcoreLocked when native engine returns -4', () {
      var resetCalls = 0;
      final appliedCalls = <(int, bool, String)>[];

      final okManager = CheatsManager(
        savesDirPath: tempSavesDir.path,
        onCheatReset: () {
          resetCalls++;
          return 0;
        },
        onCheatSet: (idx, enabled, code) {
          appliedCalls.add((idx, enabled, code));
          return 0;
        },
      );

      const cheats = <CheatEntry>[
        CheatEntry(index: 0, desc: 'A', code: 'AAAA', enabled: true),
        CheatEntry(index: 1, desc: 'B', code: 'BBBB', enabled: false),
      ];

      final okRes = okManager.applyAll(cheats);
      expect(okRes.hardcoreLocked, isFalse);
      expect(okRes.appliedCount, 2);
      expect(okRes.failedCount, 0);
      expect(resetCalls, 1);
      expect(appliedCalls, <(int, bool, String)>[
        (0, true, 'AAAA'),
        (1, false, 'BBBB'),
      ]);

      final lockedManager = CheatsManager(
        savesDirPath: tempSavesDir.path,
        onCheatReset: () => 0,
        onCheatSet: (idx, enabled, code) => CheatsManager.raHardcoreLockedCode,
      );

      final lockedRes = lockedManager.applyAll(cheats);
      expect(lockedRes.hardcoreLocked, isTrue);
    });
  });
}
