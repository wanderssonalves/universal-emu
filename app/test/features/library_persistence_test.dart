import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/features/cores/cores_screen.dart';
import 'package:universal_emu/features/library/library_persistence.dart';

void main() {
  group('LibraryPersistence', () {
    test('distingue primeira execução (null) e biblioteca vazia ([]) sem injetar jogos falsos', () async {
      final firstRun = await LibraryPersistence.loadFromJson(null);
      expect(firstRun.status, LibraryLoadStatus.firstRun);
      expect(firstRun.games, isEmpty);

      final emptyArray = await LibraryPersistence.loadFromJson('[]');
      expect(emptyArray.status, LibraryLoadStatus.empty);
      expect(emptyArray.games, isEmpty);

      final emptyString = await LibraryPersistence.loadFromJson('   ');
      expect(emptyString.status, LibraryLoadStatus.empty);
      expect(emptyString.games, isEmpty);
    });

    test('preserva library.json corrompido como backup e retorna status corrupt', () async {
      final tempDir = await Directory.systemTemp.createTemp('ue_lib_corrupt_');
      try {
        const corruptContent = '{"broken": [1, 2, 3';
        final result = await LibraryPersistence.loadFromJson(
          corruptContent,
          dataRootDir: tempDir.path,
        );

        expect(result.status, LibraryLoadStatus.corrupt);
        expect(result.games, isEmpty);
        expect(result.backupPath, isNotNull);

        final backupFile = File(result.backupPath!);
        expect(backupFile.existsSync(), isTrue);
        expect(await backupFile.readAsString(), corruptContent);
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('CatalogExtensions', () {
    test('deriva extensões do catálogo incluindo nro e nca para Nintendo Switch', () {
      const catalogJson = '''
      {
        "cores": [
          {"id": "mgba", "extensions": ["gba"]},
          {"id": "ue_switch", "extensions": [".nro", "nsp", "xci", ".nca"]}
        ]
      }
      ''';
      const fallback = <CoreItem>[
        CoreItem(
          id: 'snes9x',
          name: 'Snes9x',
          system: 'Super Nintendo',
          extensions: ['sfc', 'smc'],
          requiresBios: false,
          version: 'v1.62',
        ),
      ];

      final exts = CatalogExtensions.derive(
        catalogJson: catalogJson,
        fallbackCatalog: fallback,
      );

      expect(exts, containsAll(<String>['gba', 'sfc', 'smc', 'nro', 'nsp', 'xci', 'nca']));
      expect(CatalogExtensions.isSupportedPath(r'C:\roms\homebrew.nro', exts), isTrue);
      expect(CatalogExtensions.isSupportedPath(r'C:\roms\title.NCA', exts), isTrue);
      expect(CatalogExtensions.isSupportedPath(r'C:\roms\readme.txt', exts), isFalse);
    });
  });
}
