import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/catalog/core_catalog_parser.dart';

void main() {
  final rootCatalogFile = File('../cores_catalog.json');
  final assetCatalogFile = File('assets/cores_catalog.json');

  group('cores_catalog.json single source of truth', () {
    test('repo root and app asset catalogs are in sync', () {
      expect(
        rootCatalogFile.existsSync(),
        isTrue,
        reason: 'Expected repo root catalog at ${rootCatalogFile.path}',
      );
      expect(
        assetCatalogFile.existsSync(),
        isTrue,
        reason: 'Expected app asset catalog at ${assetCatalogFile.path}',
      );

      final rootJson =
          jsonDecode(rootCatalogFile.readAsStringSync()) as Map<String, dynamic>;
      final assetJson =
          jsonDecode(assetCatalogFile.readAsStringSync()) as Map<String, dynamic>;

      expect(assetJson['version'], equals(rootJson['version']));

      final rootCores = (rootJson['cores'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final assetCores = (assetJson['cores'] as List<dynamic>)
          .cast<Map<String, dynamic>>();

      final rootIds = rootCores.map((c) => c['id'] as String).toList();
      final assetIds = assetCores.map((c) => c['id'] as String).toList();
      expect(assetIds, equals(rootIds));

      final rootById = {for (final c in rootCores) c['id'] as String: c};
      final assetById = {for (final c in assetCores) c['id'] as String: c};

      for (final id in rootIds) {
        final rootEntry = rootById[id]!;
        final assetEntry = assetById[id]!;
        expect(
          assetEntry['extensions'],
          equals(rootEntry['extensions']),
          reason: 'Extensions mismatch for core "$id"',
        );
        expect(
          assetEntry['downloads'],
          equals(rootEntry['downloads']),
          reason: 'Downloads mismatch for core "$id"',
        );
        expect(
          assetEntry['requires_bios'],
          equals(rootEntry['requires_bios']),
          reason: 'requires_bios mismatch for core "$id"',
        );
      }
    });
  });

  group('CoreCatalogParser', () {
    test('parses all cores from assets/cores_catalog.json into valid CoreItems',
        () {
      final raw = assetCatalogFile.readAsStringSync();
      final rawJson = jsonDecode(raw) as Map<String, dynamic>;
      final expectedCount = (rawJson['cores'] as List<dynamic>).length;

      final items = CoreCatalogParser.parse(raw);

      expect(items, hasLength(expectedCount));
      expect(items.map((c) => c.id).toSet(), hasLength(expectedCount));

      for (final item in items) {
        expect(item.id, isNotEmpty);
        expect(item.name, isNotEmpty);
        expect(item.system, isNotEmpty);
        expect(item.extensions, isNotEmpty);
        expect(item.version, isNotEmpty);
      }

      final byId = {for (final item in items) item.id: item};

      expect(byId.keys, containsAll(<String>[
        'fceumm',
        'snes9x',
        'gambatte',
        'mgba',
        'mednafen_vb',
        'mupen64plus_next',
        'melonds',
        'citra',
        'dolphin',
        'genesis_plus_gx',
        'picodrive',
        'mednafen_saturn',
        'flycast',
        'pcsx_rearmed',
        'pcsx2',
        'ppsspp',
        'stella',
        'prosystem',
        'mednafen_ngp',
        'ue_ps3',
        'ue_vita',
        'ue_wiiu',
        'ue_switch',
      ]));

      expect(byId['mgba']!.name, 'mGBA');
      expect(byId['mgba']!.system, 'Game Boy Advance');
      expect(byId['mgba']!.extensions, contains('gba'));
      expect(byId['mgba']!.requiresBios, isFalse);

      expect(byId['snes9x']!.extensions, containsAll(<String>['sfc', 'smc']));
      expect(byId['snes9x']!.requiresBios, isFalse);

      expect(byId['melonds']!.extensions, containsAll(<String>['nds', 'dsi']));
      expect(byId['melonds']!.requiresBios, isFalse);

      expect(byId['pcsx_rearmed']!.extensions,
          containsAll(<String>['chd', 'cue', 'bin', 'm3u']));
      expect(byId['pcsx_rearmed']!.requiresBios, isFalse);

      expect(byId['ue_switch']!.system, 'Nintendo Switch');
      expect(byId['ue_switch']!.extensions,
          containsAll(<String>['nro', 'nsp', 'xci', 'nca']));
      expect(byId['ue_switch']!.requiresBios, isTrue);
    });

    test('maps explicit version field and handles empty or malformed JSON', () {
      expect(CoreCatalogParser.parse(''), isEmpty);
      expect(CoreCatalogParser.parse('not json'), isEmpty);

      final parsed = CoreCatalogParser.parse(jsonEncode({
        'version': 2,
        'cores': [
          {
            'id': 'custom_core',
            'name': 'Custom Core',
            'system': 'Test System',
            'extensions': ['.ROM', 'bin', 'rom'],
            'requires_bios': true,
            'version': 'v2.4.1',
          },
        ],
      }));

      expect(parsed, hasLength(1));
      expect(parsed.single.id, 'custom_core');
      expect(parsed.single.name, 'Custom Core');
      expect(parsed.single.system, 'Test System');
      expect(parsed.single.extensions, equals(<String>['rom', 'bin']));
      expect(parsed.single.requiresBios, isTrue);
      expect(parsed.single.version, 'v2.4.1');
    });
  });
}
