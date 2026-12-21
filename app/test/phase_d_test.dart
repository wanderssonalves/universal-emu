import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/l10n/locale_controller.dart';
import 'package:universal_emu/core/update/app_updater.dart';
import 'package:universal_emu/features/settings/settings_screen.dart';
import 'package:universal_emu/l10n/app_localizations.dart';

void main() {
  group('AppUpdater.compareSemVer & isNewerVersion', () {
    test('compares major, minor, patch, and v prefix accurately', () {
      expect(AppUpdater.compareSemVer('1.0.0', '1.0.0'), 0);
      expect(AppUpdater.compareSemVer('v1.0.0', '1.0.0'), 0);
      expect(AppUpdater.compareSemVer('V1.0.0+42', '1.0.0+1'), 0);
      expect(AppUpdater.compareSemVer('1.0.1', '1.0.0'), greaterThan(0));
      expect(AppUpdater.compareSemVer('1.1.0', '1.0.9'), greaterThan(0));
      expect(AppUpdater.compareSemVer('2.0.0', '1.9.9'), greaterThan(0));
      expect(AppUpdater.compareSemVer('0.9.9', '1.0.0'), lessThan(0));
      expect(AppUpdater.isNewerVersion('v1.2.0', '1.0.0'), isTrue);
      expect(AppUpdater.isNewerVersion('1.0.0', '1.0.0'), isFalse);
      expect(AppUpdater.isNewerVersion('0.9.0', '1.0.0'), isFalse);
    });

    test('handles prerelease precedence per SemVer 2.0.0', () {
      expect(AppUpdater.compareSemVer('1.0.0', '1.0.0-beta.1'), greaterThan(0));
      expect(AppUpdater.compareSemVer('1.0.0-alpha.1', '1.0.0-beta.1'),
          lessThan(0));
      expect(AppUpdater.compareSemVer('1.0.0-beta.2', '1.0.0-beta.10'),
          lessThan(0));
      expect(AppUpdater.compareSemVer('1.0.0-1', '1.0.0-alpha'), lessThan(0));
    });
  });

  group('AppUpdater 12h cache, asset matching, changelog & SHA-256', () {
    final sampleReleasesJson = jsonEncode([
      {
        'tag_name': 'v1.2.0',
        'name': 'Universal Emu v1.2.0',
        'draft': false,
        'prerelease': false,
        'html_url':
            'https://github.com/wanderssonalves/universal-emu/releases/tag/v1.2.0',
        'published_at': '2026-12-21T12:00:00Z',
        'body':
            '## Highlights\n- Added PT-BR & English i18n\n- Improved auto-updater\n\nSHA256: b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9',
        'assets': [
          {
            'name': 'UniversalEmu-Windows-x64.zip',
            'browser_download_url':
                'https://github.com/wanderssonalves/universal-emu/releases/download/v1.2.0/UniversalEmu-Windows-x64.zip',
            'size': 52428800,
            'digest':
                'sha256:b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9',
          },
          {
            'name': 'UniversalEmu-Android-arm64.apk',
            'browser_download_url':
                'https://github.com/wanderssonalves/universal-emu/releases/download/v1.2.0/UniversalEmu-Android-arm64.apk',
            'size': 31457280,
          },
          {
            'name': 'SHA256SUMS.txt',
            'browser_download_url':
                'https://github.com/wanderssonalves/universal-emu/releases/download/v1.2.0/SHA256SUMS.txt',
            'size': 256,
          },
        ],
      },
    ]);

    test('uses 12-hour cache and refreshes after TTL expires', () async {
      var now = DateTime.utc(2026, 12, 21, 10, 0, 0);
      var httpCalls = 0;

      final updater = AppUpdater(
        now: () => now,
        httpGet: (uri, headers, timeout) async {
          httpCalls++;
          expect(uri.toString(), AppUpdater.releasesApiUrl);
          expect(timeout, AppUpdater.requestTimeout);
          return UpdaterHttpResponse(
            statusCode: 200,
            body: sampleReleasesJson,
          );
        },
      );

      final first = await updater.checkForUpdates(
        currentVersion: '1.0.0',
        isAndroid: false,
        isWindows: true,
      );
      expect(httpCalls, 1);
      expect(first.fromCache, isFalse);
      expect(first.updateAvailable, isTrue);
      expect(first.latestRelease?.tagName, 'v1.2.0');
      expect(
        first.latestRelease?.matchedAsset?.name,
        'UniversalEmu-Windows-x64.zip',
      );
      expect(
        first.latestRelease?.changelog,
        contains('Added PT-BR & English i18n'),
      );
      expect(
        first.latestRelease?.expectedSha256,
        'b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9',
      );

      // 11h59m later -> still cached
      now = now.add(const Duration(hours: 11, minutes: 59));
      final second = await updater.checkForUpdates(
        currentVersion: '1.0.0',
        isAndroid: true,
        isWindows: false,
      );
      expect(httpCalls, 1);
      expect(second.fromCache, isTrue);
      expect(
        second.latestRelease?.matchedAsset?.name,
        'UniversalEmu-Android-arm64.apk',
      );

      // 2 minutes later (12h01m total) -> cache expired, refetches
      now = now.add(const Duration(minutes: 2));
      final third = await updater.checkForUpdates(
        currentVersion: '1.2.0',
        isAndroid: false,
        isWindows: true,
      );
      expect(httpCalls, 2);
      expect(third.fromCache, isFalse);
      expect(third.status, UpdateCheckStatus.upToDate);
      expect(third.updateAvailable, isFalse);
    });

    test('verifySha256 validates bytes and files accurately', () async {
      // SHA-256("hello world")
      const helloWorldHash =
          'b94d27b9934d3e08a52e52d7da7dabfac484efe37a5380ee9088f7ace2efcde9';
      final bytes = utf8.encode('hello world');

      expect(AppUpdater.verifySha256(bytes, helloWorldHash), isTrue);
      expect(
        AppUpdater.verifySha256(bytes, 'sha256:${helloWorldHash.toUpperCase()}'),
        isTrue,
      );
      expect(
        AppUpdater.verifySha256(
          utf8.encode('tampered'),
          helloWorldHash,
        ),
        isFalse,
      );
      expect(AppUpdater.verifySha256(bytes, 'not-a-valid-hash'), isFalse);

      final tempDir = await Directory.systemTemp.createTemp('ue_updater_test_');
      try {
        final file = File('${tempDir.path}${Platform.pathSeparator}sample.bin');
        await file.writeAsBytes(bytes);
        expect(
          await AppUpdater.verifyFileSha256(file.path, helloWorldHash),
          isTrue,
        );
        expect(
          await AppUpdater.verifyFileSha256(
            file.path,
            '0000000000000000000000000000000000000000000000000000000000000000',
          ),
          isFalse,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('matches Windows installer & Android APK from unified latest release',
        () async {
      final unifiedPayload = jsonEncode([
        {
          'tag_name': 'latest',
          'name': 'Universal Emu — Download Oficial (Windows & Android)',
          'draft': false,
          'prerelease': false,
          'html_url':
              'https://github.com/wanderssonalves/universal-emu/releases/tag/latest',
          'body': '## Download Rápido — Universal Emu (v1.2.0)\n',
          'assets': [
            {
              'name': 'SHA256SUMS-Android.txt',
              'browser_download_url':
                  'https://example.com/SHA256SUMS-Android.txt',
              'size': 128,
            },
            {
              'name': 'SHA256SUMS-Windows.txt',
              'browser_download_url':
                  'https://example.com/SHA256SUMS-Windows.txt',
              'size': 256,
            },
            {
              'name': 'UniversalEmu-Windows-x64-Portable.zip',
              'browser_download_url':
                  'https://example.com/UniversalEmu-Windows-x64-Portable.zip',
              'size': 25000000,
            },
            {
              'name': 'UniversalEmu-Windows-x64-Setup.exe',
              'browser_download_url':
                  'https://example.com/UniversalEmu-Windows-x64-Setup.exe',
              'size': 24000000,
            },
            {
              'name': 'UniversalEmu-Android-arm64.apk',
              'browser_download_url':
                  'https://example.com/UniversalEmu-Android-arm64.apk',
              'size': 52000000,
            },
          ],
        },
      ]);

      final winUpdater = AppUpdater(
        httpGet: (_, __, ___) async =>
            UpdaterHttpResponse(statusCode: 200, body: unifiedPayload),
      );
      final winRes = await winUpdater.checkForUpdates(
        currentVersion: '1.0.0',
        isWindows: true,
        isAndroid: false,
      );
      expect(winRes.updateAvailable, isTrue);
      expect(winRes.latestRelease?.tagName, 'latest');
      expect(winRes.latestRelease?.version, '1.2.0');
      expect(
        winRes.latestRelease?.matchedAsset?.name,
        'UniversalEmu-Windows-x64-Setup.exe',
      );

      final andUpdater = AppUpdater(
        httpGet: (_, __, ___) async =>
            UpdaterHttpResponse(statusCode: 200, body: unifiedPayload),
      );
      final andRes = await andUpdater.checkForUpdates(
        currentVersion: '1.0.0',
        isWindows: false,
        isAndroid: true,
      );
      expect(andRes.updateAvailable, isTrue);
      expect(
        andRes.latestRelease?.matchedAsset?.name,
        'UniversalEmu-Android-arm64.apk',
      );
    });
  });

  group('LocaleController instant switch & persistence', () {
    test('loads, switches, and persists appLocale without clobbering settings',
        () async {
      var persistedJson = jsonEncode({
        'autoSaveLoad': true,
        'appLocale': 'en',
      });

      final controller = LocaleController(
        loadSettings: () async => persistedJson,
        saveSettings: (json) async {
          persistedJson = json;
        },
      );

      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.load();
      expect(controller.localeCode, 'en');
      expect(controller.locale, const Locale('en'));
      expect(notifications, 1);

      await controller.setLocaleCode('pt');
      expect(controller.localeCode, 'pt');
      expect(controller.locale, const Locale('pt'));
      expect(notifications, 2);

      final saved = jsonDecode(persistedJson) as Map<String, dynamic>;
      expect(saved['appLocale'], 'pt');
      expect(saved['autoSaveLoad'], isTrue);

      await controller.setLocaleCode('system');
      expect(controller.localeCode, 'system');
      expect(controller.locale, isNull);
      expect(notifications, 3);
    });

    testWidgets('switches MaterialApp locale instantaneously without restart',
        (tester) async {
      final controller = LocaleController(
        initialLocaleCode: LocaleController.ptCode,
        loadSettings: () async => null,
        saveSettings: (_) async {},
      );

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            return MaterialApp(
              locale: controller.locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (context) {
                  final l10n = AppLocalizations.of(context)!;
                  return Scaffold(
                    body: Column(
                      children: [
                        Text(l10n.settingsTitle),
                        Text(l10n.settingsLanguageTitle),
                        Text(l10n.settingsCheckUpdates),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ajustes'), findsOneWidget);
      expect(find.text('Idioma'), findsOneWidget);
      expect(find.text('Verificar Atualizações'), findsOneWidget);

      await controller.setLocaleCode('en');
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Check for Updates'), findsOneWidget);
    });

    testWidgets(
        'SettingsScreen General & System tabs render at 360x800 with 0 overflows',
        (tester) async {
      final errors = <String>[];
      final oldHandler = FlutterError.onError;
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
            locale: const Locale('pt'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SettingsScreen(
                selectedTab: 0,
                onTabChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(errors, isEmpty, reason: errors.join('\n'));
        expect(find.text('Idioma'), findsOneWidget);
        expect(find.text('Automático (Sistema)'), findsOneWidget);
        expect(find.text('Português (Brasil)'), findsOneWidget);
        expect(find.text('English'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('pt'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SettingsScreen(
                selectedTab: 5,
                onTabChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(errors, isEmpty, reason: errors.join('\n'));
        await tester.scrollUntilVisible(
          find.text('Verificar Atualizações'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pump();
        expect(find.text('v1.0.0'), findsOneWidget);
        expect(find.text('Verificar Atualizações'), findsOneWidget);
      } finally {
        FlutterError.onError = oldHandler;
      }
    });
  });

  group('ARB localization key parity', () {
    test('app_pt.arb and app_en.arb have strict 100% key parity', () {
      final ptFile = File('lib/l10n/app_pt.arb');
      final enFile = File('lib/l10n/app_en.arb');

      expect(ptFile.existsSync(), isTrue, reason: 'lib/l10n/app_pt.arb missing');
      expect(enFile.existsSync(), isTrue, reason: 'lib/l10n/app_en.arb missing');

      final ptMap = jsonDecode(ptFile.readAsStringSync()) as Map<String, dynamic>;
      final enMap = jsonDecode(enFile.readAsStringSync()) as Map<String, dynamic>;

      expect(ptMap['@@locale'], 'pt');
      expect(enMap['@@locale'], 'en');

      final ptKeys = ptMap.keys.where((k) => !k.startsWith('@')).toSet();
      final enKeys = enMap.keys.where((k) => !k.startsWith('@')).toSet();

      expect(ptKeys, isNotEmpty);
      expect(
        ptKeys.difference(enKeys),
        isEmpty,
        reason: 'Keys in app_pt.arb missing from app_en.arb',
      );
      expect(
        enKeys.difference(ptKeys),
        isEmpty,
        reason: 'Keys in app_en.arb missing from app_pt.arb',
      );

      for (final key in ptKeys) {
        expect(
          (ptMap[key] as String).trim(),
          isNotEmpty,
          reason: 'Empty PT value for key $key',
        );
        expect(
          (enMap[key] as String).trim(),
          isNotEmpty,
          reason: 'Empty EN value for key $key',
        );
      }
    });
  });
}
