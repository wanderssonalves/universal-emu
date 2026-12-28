import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/bridge/android_external_launcher.dart';
import 'package:universal_emu/core/controllers/external_session_tracker.dart';
import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/features/cores/cores_screen.dart';

const _sampleCatalog = <CoreItem>[
  CoreItem(
    id: 'mgba',
    name: 'mGBA',
    system: 'Game Boy Advance',
    extensions: ['gba'],
    requiresBios: false,
    version: 'v0.10.5',
  ),
  CoreItem(
    id: 'citra',
    name: 'Citra',
    system: 'Nintendo 3DS',
    extensions: ['3ds', 'cci'],
    requiresBios: false,
    version: 'r2104',
  ),
  CoreItem(
    id: 'ue_switch',
    name: 'Nintendo Switch',
    system: 'Nintendo Switch',
    extensions: ['nsp', 'xci'],
    requiresBios: false,
  ),
  CoreItem(
    id: 'ue_vita',
    name: 'PlayStation Vita',
    system: 'PlayStation Vita',
    extensions: ['vpk', 'zip'],
    requiresBios: false,
  ),
  CoreItem(
    id: 'ue_wiiu',
    name: 'Wii U',
    system: 'Wii U',
    extensions: ['wua', 'wux', 'rpx'],
    requiresBios: false,
  ),
  CoreItem(
    id: 'ue_ps3',
    name: 'PlayStation 3',
    system: 'PlayStation 3',
    extensions: ['iso', 'bin'],
    requiresBios: false,
  ),
];

const _mockExternalEmulators = <ExternalEmulatorInfo>[
  ExternalEmulatorInfo(
    coreId: 'ue_switch',
    packageName: 'dev.eden.eden_emulator',
    displayName: 'Eden',
    installed: true,
    versionName: '0.0.2',
    officialUrl: 'https://github.com/eden-emulator/Releases',
    isCustom: false,
  ),
  ExternalEmulatorInfo(
    coreId: 'ue_switch',
    packageName: 'org.citron.citron_emu',
    displayName: 'Citron',
    installed: true,
    versionName: '0.6.1',
    officialUrl: 'https://git.citron-emu.org/Citron/Citron',
    isCustom: false,
  ),
  ExternalEmulatorInfo(
    coreId: 'citra',
    packageName: 'org.azahar_emu.azahar',
    displayName: 'Azahar',
    installed: true,
    versionName: '2120.1',
    officialUrl: 'https://github.com/azahar-emu/azahar',
    isCustom: false,
  ),
  ExternalEmulatorInfo(
    coreId: 'citra',
    packageName: 'io.github.lime3ds.android',
    displayName: 'Lime3DS',
    installed: false,
    versionName: null,
    officialUrl: 'https://github.com/Lime3DS/lime3ds-archive',
    isCustom: false,
  ),
  ExternalEmulatorInfo(
    coreId: 'citra',
    packageName: 'io.github.mandarine3ds.mandarine',
    displayName: 'Mandarine',
    installed: false,
    versionName: null,
    officialUrl: 'https://github.com/mandarine3ds/mandarine',
    isCustom: false,
  ),
  ExternalEmulatorInfo(
    coreId: 'ue_vita',
    packageName: 'org.vita3k.emulator',
    displayName: 'Vita3K',
    installed: true,
    versionName: '0.2.0',
    officialUrl: 'https://github.com/Vita3K/Vita3K-Android',
    isCustom: false,
  ),
  ExternalEmulatorInfo(
    coreId: 'ue_wiiu',
    packageName: 'info.cemu.cemu',
    displayName: 'Cemu',
    installed: false,
    versionName: null,
    officialUrl: 'https://github.com/SSimco/Cemu/releases',
    isCustom: false,
  ),
  ExternalEmulatorInfo(
    coreId: 'ue_ps3',
    packageName: 'net.rpcsx.android',
    displayName: 'RPCSX',
    installed: false,
    versionName: null,
    officialUrl: 'https://github.com/RPCSX/rpcsx-ui-android',
    isCustom: false,
  ),
];

void main() {
  group('AndroidExternalLauncher — 3DS Vulkan external catalog', () {
    test('registers Azahar, Lime3DS, and Mandarine as optional citra external emulators', () {
      expect(
        AndroidExternalLauncher.optionalExternalCoreIds,
        containsAll(<String>['pcsx2', 'citra']),
      );

      final citraDefaults = AndroidExternalLauncher.catalogDefaults()
          .where((e) => e.coreId == 'citra')
          .toList();

      expect(
        citraDefaults.map((e) => e.packageName),
        containsAll(<String>[
          'org.azahar_emu.azahar',
          'io.github.azahar_emu.azahar',
          'io.github.lime3ds.android',
          'io.github.mandarine3ds.mandarine',
        ]),
      );
      expect(
        citraDefaults.map((e) => e.displayName),
        containsAll(<String>[
          'Azahar',
          'Azahar (GitHub)',
          'Lime3DS',
          'Mandarine',
        ]),
      );
    });
  });

  group('CoresScreen — Android External App Launcher at 360x800', () {
    testWidgets(
      'renders connected (Eden, Azahar, Vita3K) and disconnected (Cemu, RPCSX) cards with 0 overflows',
      (tester) async {
        final errors = <String>[];
        final prevHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details.exceptionAsString());
        };

        try {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: CoresScreen(
                  catalog: _sampleCatalog,
                  installedIds: const {'mgba', 'citra'},
                  onInstallOrUpdate: (_) async {},
                  onRemove: (_) async {},
                  isAndroidOverride: true,
                  externalEmulatorsOverride: _mockExternalEmulators,
                  preferredExternalPackagesOverride: const {
                    'ue_switch': 'dev.eden.eden_emulator',
                  },
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));

          expect(errors, isEmpty, reason: errors.join('\n'));

          // Scroll down to verify the external emulators section & cards
          final scrollable = find.byType(Scrollable).first;

          await tester.scrollUntilVisible(
            find.text('Emuladores Externos Android (App Launcher)'),
            200,
            scrollable: scrollable,
          );
          await tester.pump();
          expect(
            find.text('Emuladores Externos Android (App Launcher)'),
            findsOneWidget,
          );

          await tester.scrollUntilVisible(
            find.text('Conectado · Eden'),
            200,
            scrollable: scrollable,
          );
          await tester.pump();
          expect(find.text('Conectado · Eden'), findsOneWidget);
          expect(find.text('Abrir App'), findsWidgets);

          await tester.scrollUntilVisible(
            find.text('Nintendo 3DS (Azahar / Lime3DS · Vulkan)'),
            200,
            scrollable: scrollable,
          );
          await tester.pump();
          expect(
            find.text('Nintendo 3DS (Azahar / Lime3DS · Vulkan)'),
            findsOneWidget,
          );
          expect(find.text('Conectado · Azahar'), findsOneWidget);
          expect(
            find.text(
              'Opcional · Alternativa Vulkan + Async Shaders ao Citra integrado (ideal para GPUs Mali/intermediárias)',
            ),
            findsOneWidget,
          );
          // Even with 1 installed 3DS app (Azahar), optional selector shows Libretro default
          expect(find.text('Motor integrado (Libretro)'), findsOneWidget);

          // Opt in to Azahar via dropdown, then opt back out to integrated Libretro
          await tester.tap(find.text('Motor integrado (Libretro)'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Azahar').last);
          await tester.pumpAndSettle();
          expect(find.text('Azahar'), findsOneWidget);

          await tester.tap(find.text('Azahar'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Motor integrado (Libretro)').last);
          await tester.pumpAndSettle();
          expect(find.text('Motor integrado (Libretro)'), findsOneWidget);

          await tester.scrollUntilVisible(
            find.text('Conectado · Vita3K'),
            200,
            scrollable: scrollable,
          );
          await tester.pump();
          expect(find.text('Conectado · Vita3K'), findsOneWidget);

          await tester.scrollUntilVisible(
            find.text('App Externo').first,
            200,
            scrollable: scrollable,
          );
          await tester.pump();
          expect(find.text('App Externo'), findsWidgets);
          expect(
            find.text('Baixar no GitHub/Site Oficial'),
            findsWidgets,
          );

          expect(errors, isEmpty, reason: errors.join('\n'));
        } finally {
          FlutterError.onError = prevHandler;
        }
      },
    );
  });

  group('CoresScreen — Android External App Launcher at 1280x720', () {
    testWidgets(
      'renders catalogDefaults() including 3DS Azahar/Lime3DS/Mandarine cleanly at 1280x720 with 0 overflows',
      (tester) async {
        final errors = <String>[];
        final prevHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details.exceptionAsString());
        };

        try {
          tester.view.physicalSize = const Size(1280, 720);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: CoresScreen(
                  catalog: _sampleCatalog,
                  installedIds: const {'mgba', 'citra'},
                  onInstallOrUpdate: (_) async {},
                  onRemove: (_) async {},
                  isAndroidOverride: true,
                  externalEmulatorsOverride:
                      AndroidExternalLauncher.catalogDefaults(),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));

          final scrollable = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(
            find.text('Nintendo 3DS (Azahar / Lime3DS · Vulkan)'),
            200,
            scrollable: scrollable,
          );
          await tester.pump();

          expect(
            find.text('Nintendo 3DS (Azahar / Lime3DS · Vulkan)'),
            findsOneWidget,
          );
          expect(
            find.text(
              'Opcional · Alternativa Vulkan + Async Shaders ao Citra integrado (ideal para GPUs Mali/intermediárias)',
            ),
            findsOneWidget,
          );
          expect(errors, isEmpty, reason: errors.join('\n'));
        } finally {
          FlutterError.onError = prevHandler;
        }
      },
    );
  });

  group('ExternalSessionTracker', () {
    test('beginSession -> paused -> resumed after 120s invokes callback once with 120', () {
      var now = DateTime.utc(2026, 12, 23, 15, 0, 0);
      final recorded = <(String, int)>[];

      final tracker = ExternalSessionTracker(
        now: () => now,
        autoBindObserver: false,
        onSessionFinished: (gameId, elapsed) {
          recorded.add((gameId, elapsed));
        },
      );

      tracker.beginSession('switch-zelda');
      expect(tracker.isTracking, isTrue);

      now = now.add(const Duration(seconds: 1));
      tracker.didChangeAppLifecycleState(AppLifecycleState.paused);

      now = now.add(const Duration(seconds: 120));
      tracker.didChangeAppLifecycleState(AppLifecycleState.resumed);

      expect(tracker.isTracking, isFalse);
      expect(recorded, [('switch-zelda', 120)]);

      // A second resumed event must not fire the callback again.
      now = now.add(const Duration(seconds: 60));
      tracker.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(recorded, [('switch-zelda', 120)]);
    });

    test('ignores sessions shorter than 3 seconds', () {
      var now = DateTime.utc(2026, 12, 23, 15, 10, 0);
      final recorded = <(String, int)>[];

      final tracker = ExternalSessionTracker(
        now: () => now,
        autoBindObserver: false,
      );

      tracker.beginSession(
        'vita-p4g',
        onFinished: (gameId, elapsed) => recorded.add((gameId, elapsed)),
      );
      tracker.didChangeAppLifecycleState(AppLifecycleState.paused);

      now = now.add(const Duration(seconds: 2));
      tracker.didChangeAppLifecycleState(AppLifecycleState.resumed);

      expect(tracker.isTracking, isFalse);
      expect(recorded, isEmpty);
    });
  });
}
