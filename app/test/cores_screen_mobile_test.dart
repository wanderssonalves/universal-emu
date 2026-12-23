import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/features/cores/cores_screen.dart';

void main() {
  testWidgets(
      'CoresScreen on Android shows bundled badges, BIOS tiers, and External App Launcher section',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const catalog = <CoreItem>[
      CoreItem(
        id: 'mupen64plus_next',
        name: 'Mupen64Plus-Next',
        system: 'Nintendo 64',
        extensions: ['n64', 'z64', 'zip'],
        requiresBios: false,
      ),
      CoreItem(
        id: 'mgba',
        name: 'mGBA',
        system: 'Game Boy Advance',
        extensions: ['gba', 'zip'],
        requiresBios: false,
      ),
      CoreItem(
        id: 'pcsx2',
        name: 'LRPS2 / PCSX2',
        system: 'PlayStation 2',
        extensions: ['iso', 'chd', 'cso'],
        requiresBios: true,
      ),
      CoreItem(
        id: 'mednafen_saturn',
        name: 'Beetle Saturn',
        system: 'Sega Saturn',
        extensions: ['chd', 'cue'],
        requiresBios: true,
      ),
      CoreItem(
        id: 'ue_ps3',
        name: 'RPCS3',
        system: 'PlayStation 3',
        extensions: ['iso', 'pkg'],
        requiresBios: true,
      ),
      CoreItem(
        id: 'ue_switch',
        name: 'Ryujinx',
        system: 'Nintendo Switch',
        extensions: ['nsp', 'xci'],
        requiresBios: true,
      ),
    ];

    var openedBios = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoresScreen(
            catalog: catalog,
            installedIds: const {
              'mupen64plus_next',
              'mgba',
              'pcsx2',
              'mednafen_saturn',
            },
            isAndroidOverride: true,
            onOpenBiosSettings: () => openedBios = true,
            onInstallOrUpdate: (_) async {},
            onRemove: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Bundled Android cores show 'Integrado no APK · Pronto'
    expect(find.text('Integrado no APK · Pronto'), findsNWidgets(4));
    // PS2 on Android displays Play! (PS2 Android)
    expect(find.textContaining('Play! (PS2 Android)'), findsOneWidget);

    // BIOS tier badges
    expect(find.text('Sem BIOS'), findsNWidgets(2)); // N64 + PS2 Play!
    expect(find.text('BIOS Opcional'), findsOneWidget); // GBA
    expect(find.text('Requer BIOS'), findsOneWidget); // Saturn

    // Scroll down to verify Android External App Launcher section
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(
      find.text('Emuladores Externos Android (App Launcher)'),
      findsOneWidget,
    );
    expect(find.text('App Externo'), findsWidgets);
    expect(find.textContaining('Eden'), findsWidgets);
    expect(find.textContaining('RPCSX'), findsWidgets);
    // No broken 'Instalar' buttons anywhere
    expect(find.text('Instalar'), findsNothing);
    expect(openedBios, isFalse);
  });
}
