import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/features/settings/widgets/credits_licenses_screen.dart';
import 'package:universal_emu/l10n/app_localizations.dart';

void main() {
  Future<void> pumpCredits(
    WidgetTester tester, {
    required Size size,
    Locale locale = const Locale('pt'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const CreditsLicensesScreen(appVersion: '1.0.0'),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'CreditsLicensesScreen renders without overflow on Desktop 1280x720 and shows core attributions',
      (WidgetTester tester) async {
    await pumpCredits(tester, size: const Size(1280, 720));

    expect(find.text('Créditos & Licenças Open-Source'), findsOneWidget);
    expect(find.text('Sobre o Universal_Emu'), findsOneWidget);
    expect(find.textContaining('Snes9x'), findsWidgets);
    expect(find.text('mGBA'), findsOneWidget);

    final listFinder = find.byType(ListView);
    await tester.dragUntilVisible(
      find.text('Dolphin'),
      listFinder,
      const Offset(0, -300),
    );
    expect(find.text('Dolphin'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('PPSSPP'),
      listFinder,
      const Offset(0, -300),
    );
    expect(find.text('PPSSPP'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('rcheevos / RetroAchievements'),
      listFinder,
      const Offset(0, -400),
    );
    expect(find.text('Libretro API'), findsOneWidget);
    expect(find.text('rcheevos / RetroAchievements'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('Ver licenças de pacotes'),
      listFinder,
      const Offset(0, -400),
    );
    expect(find.text('Ver licenças de pacotes'), findsOneWidget);
  });

  testWidgets(
      'CreditsLicensesScreen renders without overflow on Mobile 360x800 with English i18n',
      (WidgetTester tester) async {
    await pumpCredits(
      tester,
      size: const Size(360, 800),
      locale: const Locale('en'),
    );

    expect(find.text('Credits & Open-Source Licenses'), findsOneWidget);
    expect(find.text('About Universal_Emu'), findsOneWidget);
    expect(find.textContaining('Snes9x'), findsWidgets);

    final listFinder = find.byType(ListView);
    await tester.dragUntilVisible(
      find.text('View package licenses'),
      listFinder,
      const Offset(0, -500),
    );
    expect(find.text('View package licenses'), findsOneWidget);
  });
}
