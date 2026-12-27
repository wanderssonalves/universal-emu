import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/bridge/native_bridge.dart';
import 'package:universal_emu/features/library/game_detail_screen.dart';
import 'package:universal_emu/features/library/library_screen.dart';
import 'package:universal_emu/features/player/player_screen.dart';
import 'package:universal_emu/features/settings/settings_screen.dart';

import '../fakes/fake_native_bridge.dart';

void main() {
  const viewports = <String, Size>{
    'Desktop 1280x720': TestFixtures.desktopViewport,
    'Mobile 360x800': TestFixtures.mobileViewport,
  };

  group('LibraryScreen — Desktop & Mobile viewports', () {
    for (final entry in viewports.entries) {
      testWidgets('grid view sem overflow em ${entry.key}', (tester) async {
        final errors = await TestFixtures.pumpAtViewport(
          tester,
          LibraryScreen(
            games: TestFixtures.sampleGames,
            readyCoreIds: const {'mgba', 'snes9x', 'pcsx_rearmed'},
            standaloneExes: const {},
            searchQuery: '',
            isGridView: true,
            selectedCategory: 'Todos',
            onCategoryChanged: (_) {},
            onEnsureCoreReady: (_, __) async => true,
            onSessionFinished: (_, __) {},
            onAddGame: () {},
            controllerConnected: false,
          ),
          size: entry.value,
        );
        expect(errors, isEmpty, reason: errors.join('\n'));
        expect(find.text('Super Mario World'), findsOneWidget);
      });

      testWidgets('list view sem overflow em ${entry.key}', (tester) async {
        final errors = await TestFixtures.pumpAtViewport(
          tester,
          LibraryScreen(
            games: TestFixtures.sampleGames,
            readyCoreIds: const {'mgba', 'snes9x', 'pcsx_rearmed'},
            standaloneExes: const {},
            searchQuery: '',
            isGridView: false,
            selectedCategory: 'Todos',
            onCategoryChanged: (_) {},
            onEnsureCoreReady: (_, __) async => true,
            onSessionFinished: (_, __) {},
            onAddGame: () {},
            controllerConnected: false,
          ),
          size: entry.value,
        );
        expect(errors, isEmpty, reason: errors.join('\n'));
        expect(find.text('Super Mario World'), findsOneWidget);
      });
    }
  });

  group('GameDetailScreen — Desktop & Mobile viewports', () {
    for (final entry in viewports.entries) {
      testWidgets('detalhes do jogo sem overflow em ${entry.key}',
          (tester) async {
        final errors = await TestFixtures.pumpAtViewport(
          tester,
          GameDetailScreen(
            game: TestFixtures.sampleGames.last,
            coreReady: true,
            onPlay: (_, __) {},
            onToggleFavorite: () {},
            onPickCustomCover: () {},
            onRemoveGame: () {},
          ),
          size: entry.value,
          wrapInScaffold: false,
        );
        expect(errors, isEmpty, reason: errors.join('\n'));
        expect(find.text('Final Fantasy VII'), findsOneWidget);
      });
    }
  });

  group('Sprint 4 UI & Bridge features', () {
    testWidgets('SettingsScreen General tab exibe Restaurar (.zip) sem overflow',
        (tester) async {
      for (final entry in viewports.entries) {
        final errors = await TestFixtures.pumpAtViewport(
          tester,
          SettingsScreen(
            selectedTab: 0,
            onTabChanged: (_) {},
            onScanRomFolder: (_) async => 0,
          ),
          size: entry.value,
        );
        expect(errors, isEmpty, reason: '${entry.key}: ${errors.join('\n')}');
        await tester.scrollUntilVisible(
          find.text('Restaurar (.zip)'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pump();
        expect(find.text('Backup (.zip)'), findsOneWidget);
        expect(find.text('Restaurar (.zip)'), findsOneWidget);
      }
    });

    testWidgets(
        'PlayerScreen exibe speed badge pill quando fast-forward > 1x e aceita Backspace rewind',
        (tester) async {
      final errors = await TestFixtures.pumpAtViewport(
        tester,
        const PlayerScreen(
          gameTitle: 'Metroid Fusion',
          system: 'Game Boy Advance',
          coreId: 'mgba',
          initialCanSaveState: true,
          initialShowMenu: true,
        ),
        size: TestFixtures.desktopViewport,
        wrapInScaffold: false,
      );
      expect(errors, isEmpty, reason: errors.join('\n'));

      // Badge is hidden at 1x speed.
      expect(find.byKey(const ValueKey('player-speed-badge')), findsNothing);

      // Scroll quick menu to Velocidade and select 2x.
      await tester.scrollUntilVisible(
        find.text('2x'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      await tester.tap(find.text('2x'));
      await tester.pump();
      expect(find.byKey(const ValueKey('player-speed-badge')), findsOneWidget);

      // Close menu and trigger Backspace rewind shortcut.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      expect(find.textContaining('Rewind'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    test('FakeNativeBridge e NativeBridge optional FFI stubs funcionam sem crash',
        () async {
      final fake = FakeNativeBridge();
      expect(fake.rewindStep(), isTrue);
      expect(fake.rewindStepsTaken, 1);
      expect(fake.setRewindEnabled(false), isTrue);
      expect(fake.rewindStep(), isFalse);
      expect(await fake.importSavesZip('/tmp/backup.zip'), isTrue);
      expect(fake.importedSaveZips, ['/tmp/backup.zip']);

      // Optional FFI lookups on NativeBridge must never throw even when DLL is absent.
      expect(NativeBridge.instance.rewindStep(), isA<bool>());
      expect(NativeBridge.instance.setRewindEnabled(true), isA<bool>());
      expect(
        await NativeBridge.instance.importSavesZip('/nonexistent/backup.zip'),
        isFalse,
      );
    });
  });
}
