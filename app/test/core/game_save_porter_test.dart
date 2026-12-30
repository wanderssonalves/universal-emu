import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/cloud/cloud_sync_service.dart';
import 'package:universal_emu/core/cloud/game_save_porter.dart';
import 'package:universal_emu/features/library/widgets/game_detail_tabs.dart';

import '../fakes/fake_native_bridge.dart';

void main() {
  group('GameSavePorter', () {
    late Directory tempRoot;
    late Directory savesDir;
    late Directory externalDir;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('ue_save_porter_');
      savesDir = Directory('${tempRoot.path}${Platform.pathSeparator}saves')
        ..createSync(recursive: true);
      externalDir =
          Directory('${tempRoot.path}${Platform.pathSeparator}external')
            ..createSync(recursive: true);
    });

    tearDown(() async {
      if (tempRoot.existsSync()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test(
        'imports external .sav as canonical .srm with pre-overwrite backup and discovers saves',
        () async {
      final sep = Platform.pathSeparator;
      final existing = File('${savesDir.path}${sep}PK EMR (PT-BR).srm');
      await existing.writeAsString('old-sram-progress', flush: true);

      final downloadedSav = File('${externalDir.path}${sep}emerald_web.sav');
      await downloadedSav.writeAsString('new-imported-sav', flush: true);

      final res = await GameSavePorter.importSaveForGame(
        savesDir: savesDir.path,
        coreId: 'mgba',
        gameStem: 'PK EMR (PT-BR)',
        gameTitle: 'PK EMR (PT-BR)',
        sourcePath: downloadedSav.path,
      );

      expect(res.ok, isTrue);
      expect(await existing.readAsString(), 'new-imported-sav');

      // Existing save was backed up inside .cloud_backups/ before overwrite
      final backupDir = Directory(
        '${savesDir.path}${sep}${CloudSyncService.backupsDirName}',
      );
      expect(backupDir.existsSync(), isTrue);
      final backups = backupDir.listSync().whereType<File>().toList();
      expect(backups, hasLength(1));
      expect(await backups.first.readAsString(), 'old-sram-progress');

      // Also import a save state into slot 1
      final stateFile = File('${externalDir.path}${sep}emerald.state0');
      await stateFile.writeAsString('slot-state-bytes', flush: true);
      final stateRes = await GameSavePorter.importSaveForGame(
        savesDir: savesDir.path,
        coreId: 'mgba',
        gameStem: 'PK EMR (PT-BR)',
        gameTitle: 'PK EMR (PT-BR)',
        sourcePath: stateFile.path,
        targetStateSlot: 1,
      );
      expect(stateRes.ok, isTrue);

      final discovered = GameSavePorter.listGameSaves(
        savesDir: savesDir.path,
        coreId: 'mgba',
        gameStem: 'PK EMR (PT-BR)',
        gameTitle: 'PK EMR (PT-BR)',
      );
      expect(discovered, hasLength(2));
      expect(discovered.first.isSaveState, isFalse);
      expect(discovered.first.fileName, 'PK EMR (PT-BR).srm');
      expect(discovered.last.isSaveState, isTrue);
      expect(discovered.last.fileName, 'PK_EMR__PT-BR__slot1.state');
    });

    test('rejects unsupported file extensions cleanly', () async {
      final badFile =
          File('${externalDir.path}${Platform.pathSeparator}notes.txt');
      await badFile.writeAsString('not a save', flush: true);

      final res = await GameSavePorter.importSaveForGame(
        savesDir: savesDir.path,
        coreId: 'mgba',
        gameStem: 'emerald',
        gameTitle: 'Pokemon Emerald',
        sourcePath: badFile.path,
      );
      expect(res.ok, isFalse);
      expect(res.message, contains('não reconhecido'));
    });

    testWidgets(
        'GameDetailSavesTab renders Import/Export controls without overflow on Desktop and Mobile',
        (tester) async {
      final srm = File(
        '${savesDir.path}${Platform.pathSeparator}emerald.srm',
      )..writeAsStringSync('srm-data');
      final saves = <DiscoveredGameSave>[
        DiscoveredGameSave(
          file: srm,
          fileName: 'emerald.srm',
          relativePath: 'emerald.srm',
          isSaveState: false,
          sizeBytes: 8,
          modifiedLocal: DateTime.now(),
        ),
      ];

      for (final viewport in const <Size>[
        TestFixtures.desktopViewport,
        TestFixtures.mobileViewport,
      ]) {
        final errors = await TestFixtures.pumpAtViewport(
          tester,
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: GameDetailSavesTab(
              statePathForSlot: (s) => '${savesDir.path}/none_$s.state',
              thumbPathForSlot: (s) => '${savesDir.path}/none_$s.png',
              onSelectSlot: (_) {},
              gameSaves: saves,
              onImportSave: () {},
              onExportSave: (_) {},
            ),
          ),
          size: viewport,
        );
        expect(errors, isEmpty, reason: 'Overflow on $viewport');
        expect(
          find.byKey(const ValueKey<String>('game-detail-import-save-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('game-detail-export-emerald.srm')),
          findsOneWidget,
        );
      }
    });
  });
}
