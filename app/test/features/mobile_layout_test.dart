import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/features/cores/cores_screen.dart';
import 'package:universal_emu/features/home/home_screen.dart';
import 'package:universal_emu/features/library/library_screen.dart';
import 'package:universal_emu/features/onboarding/onboarding_screen.dart';
import 'package:universal_emu/features/profile/profile_screen.dart';
import 'package:universal_emu/features/settings/settings_screen.dart';

const _sampleCores = <CoreItem>[
  CoreItem(
    id: 'mgba',
    name: 'mGBA',
    system: 'Game Boy Advance',
    extensions: ['gba'],
    requiresBios: false,
    version: 'v0.10.5',
  ),
  CoreItem(
    id: 'snes9x',
    name: 'Snes9x',
    system: 'Super Nintendo',
    extensions: ['sfc', 'smc'],
    requiresBios: false,
    version: 'v1.62',
  ),
  CoreItem(
    id: 'melonds',
    name: 'melonDS',
    system: 'Nintendo DS',
    extensions: ['nds'],
    requiresBios: false,
    version: 'v0.9.5',
  ),
];

const _sampleGames = <GameItem>[
  GameItem(
    id: 'g1',
    title: 'Pokemon Emerald Version (PT-BR)',
    system: 'Game Boy Advance',
    coreId: 'mgba',
    coreName: 'mGBA',
    romPath: '/fake/emerald.gba',
    genre: 'UE-GBA',
    accent: Color(0xFF4F6EF7),
  ),
  GameItem(
    id: 'g2',
    title: 'Super Mario World',
    system: 'Super Nintendo',
    coreId: 'snes9x',
    coreName: 'Snes9x',
    romPath: '/fake/smw.sfc',
    genre: 'UE-SNES',
    accent: Color(0xFF8B5CF6),
  ),
];

Future<List<String>> _pumpAtMobileSize(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(360, 800),
}) async {
  final errors = <String>[];
  final prevHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    errors.add(details.exceptionAsString());
  };
  try {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(body: child),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  } finally {
    FlutterError.onError = prevHandler;
  }
  return errors;
}

void main() {
  testWidgets('OnboardingScreen sem overflow em 360x800', (tester) async {
    final errors = await _pumpAtMobileSize(
      tester,
      OnboardingScreen(
        onComplete: () {},
        cores: _sampleCores,
        readyCoreIds: const {'mgba'},
      ),
    );
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  testWidgets('HomeScreen sem overflow em 360x800', (tester) async {
    final errors = await _pumpAtMobileSize(
      tester,
      HomeScreen(
        games: _sampleGames,
        onPlayGame: (_) {},
        onOpenDetails: (_) {},
        onOpenLibrary: () {},
        onAddGame: () {},
      ),
    );
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  testWidgets('LibraryScreen sem overflow em 360x800', (tester) async {
    final errors = await _pumpAtMobileSize(
      tester,
      LibraryScreen(
        games: _sampleGames,
        readyCoreIds: const {'mgba', 'snes9x'},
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
    );
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  testWidgets('CoresScreen sem overflow em 360x800', (tester) async {
    final errors = await _pumpAtMobileSize(
      tester,
      CoresScreen(
        catalog: _sampleCores,
        installedIds: const {'mgba'},
        searchQuery: '',
        onInstallOrUpdate: (_) async {},
        onRemove: (_) async {},
      ),
    );
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  testWidgets('ProfileScreen sem overflow em 360x800', (tester) async {
    final errors = await _pumpAtMobileSize(
      tester,
      ProfileScreen(
        totalGames: 2,
        totalPlaySeconds: 3600,
        onOpenRetroSettings: () {},
      ),
    );
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  const settingsTabs = <int, String>{
    0: 'Geral',
    1: 'Pastas',
    2: 'Controles',
    3: 'Conquistas',
    4: 'Gráficos',
    5: 'Sistema',
  };

  for (final entry in settingsTabs.entries) {
    testWidgets(
      'SettingsScreen aba ${entry.key} (${entry.value}) sem overflow em 360x800',
      (tester) async {
        final errors = await _pumpAtMobileSize(
          tester,
          SettingsScreen(
            selectedTab: entry.key,
            onTabChanged: (_) {},
            onScanRomFolder: (_) async => 0,
          ),
        );
        expect(errors, isEmpty, reason: errors.join('\n'));
      },
    );
  }
}
