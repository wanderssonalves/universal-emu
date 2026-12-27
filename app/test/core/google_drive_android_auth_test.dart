import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/cloud/google_drive_auth.dart';

void main() {
  group('GoogleDriveTokens authMode serialization', () {
    test('roundtrips android-gis tokens with empty refreshToken', () {
      final expires = DateTime.utc(2026, 12, 23, 18, 0, 0);
      final tokens = GoogleDriveTokens(
        accessToken: 'ya29.gis-access-token',
        refreshToken: '',
        expiresAtUtc: expires,
        accountEmail: 'android.user@gmail.com',
        authMode: GoogleDriveTokens.authModeAndroidGis,
      );

      final encoded = tokens.toJson();
      expect(encoded['authMode'], 'android-gis');
      expect(encoded['access_token'], 'ya29.gis-access-token');
      expect(encoded['refresh_token'], '');
      expect(encoded['accountEmail'], 'android.user@gmail.com');

      final decoded = GoogleDriveTokens.fromJson(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.isAndroidGis, isTrue);
      expect(decoded.authMode, 'android-gis');
      expect(decoded.accessToken, 'ya29.gis-access-token');
      expect(decoded.refreshToken, '');
      expect(decoded.accountEmail, 'android.user@gmail.com');
      expect(decoded.expiresAtUtc, expires);
    });

    test('defaults authMode to oauth-pkce for legacy persisted JSON', () {
      final decoded = GoogleDriveTokens.fromJson(<String, dynamic>{
        'access_token': 'ya29.legacy-access',
        'refresh_token': '1//legacy-refresh',
        'expiresAtUtc': '2026-12-23T18:00:00.000Z',
        'accountEmail': 'desktop.user@gmail.com',
      });

      expect(decoded, isNotNull);
      expect(decoded!.isAndroidGis, isFalse);
      expect(decoded.authMode, GoogleDriveTokens.authModeOAuthPkce);
      expect(decoded.refreshToken, '1//legacy-refresh');

      // Legacy oauth-pkce without refresh_token remains invalid.
      final invalid = GoogleDriveTokens.fromJson(<String, dynamic>{
        'access_token': 'ya29.legacy-access',
        'refresh_token': '',
        'expiresAtUtc': '2026-12-23T18:00:00.000Z',
      });
      expect(invalid, isNull);
    });
  });

  group('GoogleDriveAuthStore Android 2-layer authentication', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('ue_android_auth_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<String?> fakeProtect(String plain) async =>
        'ENC:${base64Encode(utf8.encode(plain))}';

    Future<String?> fakeUnprotect(String cipher) async {
      if (!cipher.startsWith('ENC:')) return null;
      return utf8.decode(base64Decode(cipher.substring(4)));
    }

    test('Layer 1: signs in via native GIS (interactive=true) and refreshes silently (interactive=false)',
        () async {
      final recordedInteractiveFlags = <bool>[];
      var tokenEndpointHits = 0;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((HttpRequest req) async {
        tokenEndpointHits++;
        req.response.statusCode = 500;
        await req.response.close();
      });

      final store = GoogleDriveAuthStore(
        dataRootDir: tempDir.path,
        protectSecret: fakeProtect,
        unprotectSecret: fakeUnprotect,
        tokenEndpoint: 'http://127.0.0.1:${server.port}/token',
        isAndroidOverride: true,
        androidNativeAuthorizeOverride: (bool interactive) async {
          recordedInteractiveFlags.add(interactive);
          if (interactive) {
            return <String, dynamic>{
              'accessToken': 'gis_initial_token',
              'grantedScopes': <String>[kGoogleDriveScope],
              'accountEmail': 'gamer@gmail.com',
            };
          }
          return <String, dynamic>{
            'accessToken': 'gis_refreshed_silent_token',
            'grantedScopes': <String>[kGoogleDriveScope],
            'accountEmail': 'gamer@gmail.com',
          };
        },
      );

      // 1. Interactive sign-in via native GIS.
      final signedIn = await store.authenticate();
      expect(recordedInteractiveFlags, <bool>[true]);
      expect(signedIn.accessToken, 'gis_initial_token');
      expect(signedIn.refreshToken, '');
      expect(signedIn.accountEmail, 'gamer@gmail.com');
      expect(signedIn.authMode, GoogleDriveTokens.authModeAndroidGis);
      expect(signedIn.isAndroidGis, isTrue);

      // Reload from encrypted storage to verify persistence of android-gis mode.
      final reloaded = await store.load();
      expect(reloaded, isNotNull);
      expect(reloaded!.isAndroidGis, isTrue);
      expect(reloaded.accessToken, 'gis_initial_token');

      // 2. Simulate near-expiry token and verify silent refresh (interactive=false).
      await store.save(
        signedIn.copyWith(
          expiresAtUtc: DateTime.now().toUtc().add(const Duration(seconds: 20)),
        ),
      );
      final refreshedToken = await store.getValidAccessToken();
      expect(refreshedToken, 'gis_refreshed_silent_token');
      expect(recordedInteractiveFlags, <bool>[true, false]);
      expect(tokenEndpointHits, 0);
      expect(store.currentTokens?.isAndroidGis, isTrue);
    });

    test('Layer 1 silent refresh throws actionable error on RESOLUTION_REQUIRED',
        () async {
      final store = GoogleDriveAuthStore(
        dataRootDir: tempDir.path,
        protectSecret: fakeProtect,
        unprotectSecret: fakeUnprotect,
        isAndroidOverride: true,
        androidNativeAuthorizeOverride: (bool interactive) async {
          throw PlatformException(
            code: 'RESOLUTION_REQUIRED',
            message: 'Interactive sign-in required.',
          );
        },
      );

      await store.save(
        GoogleDriveTokens(
          accessToken: 'expired_gis_token',
          refreshToken: '',
          expiresAtUtc: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
          accountEmail: 'gamer@gmail.com',
          authMode: GoogleDriveTokens.authModeAndroidGis,
        ),
      );

      await expectLater(
        store.getValidAccessToken(),
        throwsA(isA<GoogleDriveAuthException>()),
      );
    });

    test('Layer 2: automatically falls back to loopback HTTP flow on PLAY_SERVICES_UNAVAILABLE',
        () async {
      await GoogleDriveOAuthConfig.save(
        tempDir.path,
        desktopClientId: 'desktop-fallback-id.apps.googleusercontent.com',
        desktopClientSecret: 'GOCSPX-fallback-secret',
      );

      final tokenServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => tokenServer.close(force: true));

      String? capturedTokenBody;
      tokenServer.listen((HttpRequest req) async {
        if (req.uri.path == '/token') {
          capturedTokenBody = await utf8.decodeStream(req);
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(<String, dynamic>{
            'access_token': 'loopback_access_token',
            'refresh_token': 'loopback_refresh_token',
            'expires_in': 3600,
          }));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/about') {
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(<String, dynamic>{
            'user': <String, dynamic>{'emailAddress': 'fallback@gmail.com'},
          }));
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      Uri? launchedAuthUri;
      final store = GoogleDriveAuthStore(
        dataRootDir: tempDir.path,
        protectSecret: fakeProtect,
        unprotectSecret: fakeUnprotect,
        tokenEndpoint: 'http://127.0.0.1:${tokenServer.port}/token',
        aboutEndpoint: 'http://127.0.0.1:${tokenServer.port}/about',
        isAndroidOverride: true,
        androidNativeAuthorizeOverride: (bool interactive) async {
          throw PlatformException(
            code: 'PLAY_SERVICES_UNAVAILABLE',
            message: 'Google Play Services unavailable on this device.',
          );
        },
        openBrowserOverride: (String url) async {
          launchedAuthUri = Uri.parse(url);
          final redirectUri =
              Uri.parse(launchedAuthUri!.queryParameters['redirect_uri']!);
          final state = launchedAuthUri!.queryParameters['state']!;

          // Simulate browser redirect back to local loopback server.
          final client = HttpClient();
          try {
            final callbackUri = redirectUri.replace(
              queryParameters: <String, String>{
                'code': 'test_auth_code_xyz',
                'state': state,
              },
            );
            final req = await client.getUrl(callbackUri);
            final res = await req.close();
            expect(res.statusCode, HttpStatus.ok);
            await res.drain<void>();
          } finally {
            client.close(force: true);
          }
        },
      );

      final tokens = await store.authenticate();

      expect(launchedAuthUri, isNotNull);
      expect(
        launchedAuthUri!.queryParameters['client_id'],
        'desktop-fallback-id.apps.googleusercontent.com',
      );
      expect(
        launchedAuthUri!.queryParameters['redirect_uri'],
        matches(RegExp(r'^http://127\.0\.0\.1:\d+/callback$')),
      );
      expect(capturedTokenBody, isNotNull);
      expect(
        capturedTokenBody!,
        contains('client_id=desktop-fallback-id.apps.googleusercontent.com'),
      );
      expect(
        capturedTokenBody!,
        contains('client_secret=GOCSPX-fallback-secret'),
      );
      expect(capturedTokenBody!, contains('code=test_auth_code_xyz'));

      expect(tokens.accessToken, 'loopback_access_token');
      expect(tokens.refreshToken, 'loopback_refresh_token');
      expect(tokens.accountEmail, 'fallback@gmail.com');
      expect(tokens.authMode, GoogleDriveTokens.authModeOAuthPkce);
      expect(tokens.isAndroidGis, isFalse);
    });

    test('Layer 2: falls back to loopback when MissingPluginException is thrown',
        () async {
      await GoogleDriveOAuthConfig.save(
        tempDir.path,
        desktopClientId: 'desktop-missing-plugin.apps.googleusercontent.com',
      );

      final tokenServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => tokenServer.close(force: true));
      tokenServer.listen((HttpRequest req) async {
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(<String, dynamic>{
          'access_token': 'missing_plugin_access',
          'refresh_token': 'missing_plugin_refresh',
          'expires_in': 3600,
        }));
        await req.response.close();
      });

      final store = GoogleDriveAuthStore(
        dataRootDir: tempDir.path,
        protectSecret: fakeProtect,
        unprotectSecret: fakeUnprotect,
        tokenEndpoint: 'http://127.0.0.1:${tokenServer.port}/token',
        aboutEndpoint: 'http://127.0.0.1:${tokenServer.port}/about',
        isAndroidOverride: true,
        androidNativeAuthorizeOverride: (bool interactive) async {
          throw MissingPluginException('No implementation found for authorizeDrive');
        },
        openBrowserOverride: (String url) async {
          final authUri = Uri.parse(url);
          final redirectUri =
              Uri.parse(authUri.queryParameters['redirect_uri']!);
          final state = authUri.queryParameters['state']!;
          final client = HttpClient();
          try {
            final req = await client.getUrl(
              redirectUri.replace(
                queryParameters: <String, String>{
                  'code': 'code_missing_plugin',
                  'state': state,
                },
              ),
            );
            final res = await req.close();
            await res.drain<void>();
          } finally {
            client.close(force: true);
          }
        },
      );

      final tokens = await store.authenticate();
      expect(tokens.accessToken, 'missing_plugin_access');
      expect(tokens.authMode, GoogleDriveTokens.authModeOAuthPkce);
    });
  });
}
