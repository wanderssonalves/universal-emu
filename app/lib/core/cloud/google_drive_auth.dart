import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;

import '../bridge/native_bridge.dart';
import 'cloud_sync_manifest.dart';

const String kGoogleDriveScope = 'https://www.googleapis.com/auth/drive.file';
const String kGoogleAuthEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
const String kGoogleTokenEndpoint = 'https://oauth2.googleapis.com/token';
const String kGoogleRevokeEndpoint = 'https://oauth2.googleapis.com/revoke';
const String kGoogleDriveAboutEndpoint =
    'https://www.googleapis.com/drive/v3/about?fields=user(emailAddress)';
const String kAndroidOAuthRedirectPath = '/oauth2redirect';

final RegExp _kRfc3986SchemePattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*$');

/// Computes the official Google OAuth 2.0 reversed Android Client ID redirect URI:
/// `<PREFIX>.apps.googleusercontent.com` -> `com.googleusercontent.apps.<PREFIX>:/oauth2redirect`.
///
/// Validates that the scheme strictly conforms to RFC 3986 (no underscores `_`).
String androidOAuthRedirectUriForClientId(String clientId) {
  final trimmed = clientId.trim();
  const suffix = '.apps.googleusercontent.com';
  if (trimmed.isEmpty ||
      !trimmed.toLowerCase().endsWith(suffix) ||
      trimmed.length <= suffix.length) {
    throw const GoogleDriveAuthException(
      'Client ID Android inválido: esperado formato "<prefixo>.apps.googleusercontent.com".',
    );
  }
  final prefix = trimmed.substring(0, trimmed.length - suffix.length);
  final scheme = 'com.googleusercontent.apps.$prefix';
  if (scheme.contains('_') || !_kRfc3986SchemePattern.hasMatch(scheme)) {
    throw GoogleDriveAuthException(
      'Scheme OAuth Android inválido pela RFC 3986: "$scheme".',
    );
  }
  return '$scheme:$kAndroidOAuthRedirectPath';
}

const String _kEnvDesktopClientId =
    String.fromEnvironment('GOOGLE_DRIVE_CLIENT_ID_DESKTOP');
const String _kEnvDesktopClientSecret =
    String.fromEnvironment('GOOGLE_DRIVE_CLIENT_SECRET_DESKTOP');
const String _kEnvAndroidClientId =
    String.fromEnvironment('GOOGLE_DRIVE_CLIENT_ID_ANDROID');

const MethodChannel _kAndroidAuthChannel =
    MethodChannel('universal_emu/android');

const String _kPkceCharset =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';

/// Pure-Dart RFC 7636 PKCE code verifier (43..128 unreserved characters).
String generateCodeVerifier({int length = 64, Random? random}) {
  if (length < 43 || length > 128) {
    throw RangeError.range(length, 43, 128, 'length');
  }
  final rng = random ?? Random.secure();
  final chars = List<int>.generate(
    length,
    (_) => _kPkceCharset.codeUnitAt(rng.nextInt(_kPkceCharset.length)),
    growable: false,
  );
  return String.fromCharCodes(chars);
}

/// Pure-Dart RFC 7636 PKCE S256 challenge: `BASE64URL-ENCODE(SHA256(ASCII(verifier)))`
/// without `=` padding.
String computeS256Challenge(String verifier) {
  final digest = sha256Bytes(ascii.encode(verifier));
  return base64Url.encode(digest).replaceAll('=', '');
}

/// Cryptographically random anti-CSRF `state` token (base64url without padding).
String generateState({int byteLength = 24, Random? random}) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(byteLength, (_) => rng.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// Exception thrown during Google Drive OAuth2 authentication or token refresh.
class GoogleDriveAuthException implements Exception {
  final String message;
  final int? statusCode;

  const GoogleDriveAuthException(this.message, {this.statusCode});

  @override
  String toString() => statusCode != null
      ? 'GoogleDriveAuthException($statusCode): $message'
      : 'GoogleDriveAuthException: $message';
}

/// Specific exception thrown when no OAuth2 Client ID is configured yet.
class GoogleDriveMissingConfigException extends GoogleDriveAuthException {
  const GoogleDriveMissingConfigException()
      : super(
          'Client ID do Google Drive não configurado. '
          'Configure suas credenciais OAuth do Google Cloud para continuar.',
        );
}

/// OAuth2 client configuration resolved from `--dart-define` and optional
/// `<data_root>/cloud_sync_config.json`.
class GoogleDriveOAuthConfig {
  static const String configFileName = 'cloud_sync_config.json';

  final String desktopClientId;
  final String desktopClientSecret;
  final String androidClientId;

  const GoogleDriveOAuthConfig({
    required this.desktopClientId,
    this.desktopClientSecret = '',
    required this.androidClientId,
  });

  String get currentPlatformClientId =>
      Platform.isAndroid ? androidClientId : desktopClientId;

  String get currentPlatformClientSecret =>
      Platform.isAndroid ? '' : desktopClientSecret;

  bool get hasCurrentPlatformClientId =>
      Platform.isAndroid ? true : currentPlatformClientId.isNotEmpty;

  static File configFile(String dataRootDir) =>
      File('$dataRootDir${Platform.pathSeparator}$configFileName');

  /// Parses either a Google Cloud Console downloaded OAuth JSON
  /// (`{"installed": {"client_id": ..., "client_secret": ...}}`) or a flat
  /// `cloud_sync_config.json` object.
  static ({String? clientId, String? clientSecret})? parseCredentialsJson(
    String rawJson,
  ) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return null;
      final nested = decoded['installed'] ?? decoded['web'];
      final map = nested is Map ? nested : decoded;
      final id = (map['client_id'] ??
              map['desktopClientId'] ??
              map['GOOGLE_DRIVE_CLIENT_ID_DESKTOP'] ??
              map['desktop_client_id'] ??
              map['androidClientId'] ??
              map['GOOGLE_DRIVE_CLIENT_ID_ANDROID'])
          ?.toString()
          .trim();
      final secret = (map['client_secret'] ??
              map['desktopClientSecret'] ??
              map['GOOGLE_DRIVE_CLIENT_SECRET_DESKTOP'] ??
              map['desktop_client_secret'])
          ?.toString()
          .trim();
      if (id == null || id.isEmpty) return null;
      return (clientId: id, clientSecret: secret);
    } catch (_) {
      return null;
    }
  }

  static Future<GoogleDriveOAuthConfig> load(String dataRootDir) async {
    var desktop = _kEnvDesktopClientId.trim();
    var desktopSecret = _kEnvDesktopClientSecret.trim();
    var android = _kEnvAndroidClientId.trim();

    final file = configFile(dataRootDir);
    if (file.existsSync()) {
      try {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final nested = decoded['installed'];
          final map = nested is Map ? nested : decoded;
          final fileDesktop = (map['desktopClientId'] ??
                  map['GOOGLE_DRIVE_CLIENT_ID_DESKTOP'] ??
                  map['desktop_client_id'] ??
                  (nested is Map ? map['client_id'] : null))
              ?.toString()
              .trim();
          final fileDesktopSecret = (map['desktopClientSecret'] ??
                  map['GOOGLE_DRIVE_CLIENT_SECRET_DESKTOP'] ??
                  map['desktop_client_secret'] ??
                  (nested is Map ? map['client_secret'] : null))
              ?.toString()
              .trim();
          final fileAndroid = (decoded['androidClientId'] ??
                  decoded['GOOGLE_DRIVE_CLIENT_ID_ANDROID'] ??
                  decoded['android_client_id'])
              ?.toString()
              .trim();
          if (fileDesktop != null && fileDesktop.isNotEmpty) {
            desktop = fileDesktop;
          }
          if (fileDesktopSecret != null && fileDesktopSecret.isNotEmpty) {
            desktopSecret = fileDesktopSecret;
          }
          if (fileAndroid != null && fileAndroid.isNotEmpty) {
            android = fileAndroid;
          }
        }
      } catch (_) {
        // Ignore malformed config file and fall back to compile-time defines.
      }
    }

    return GoogleDriveOAuthConfig(
      desktopClientId: desktop,
      desktopClientSecret: desktopSecret,
      androidClientId: android,
    );
  }

  static Future<void> save(
    String dataRootDir, {
    String? desktopClientId,
    String? desktopClientSecret,
    String? androidClientId,
  }) async {
    final existing = await load(dataRootDir);
    final mergedDesktop = desktopClientId != null
        ? desktopClientId.trim()
        : existing.desktopClientId;
    final mergedDesktopSecret = desktopClientSecret != null
        ? desktopClientSecret.trim()
        : existing.desktopClientSecret;
    final mergedAndroid = androidClientId != null
        ? androidClientId.trim()
        : existing.androidClientId;

    final dir = Directory(dataRootDir);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final file = configFile(dataRootDir);
    final tmp = File('${file.path}.tmp');
    final payload = <String, dynamic>{
      if (mergedDesktop.isNotEmpty) 'desktopClientId': mergedDesktop,
      if (mergedDesktopSecret.isNotEmpty)
        'desktopClientSecret': mergedDesktopSecret,
      if (mergedAndroid.isNotEmpty) 'androidClientId': mergedAndroid,
    };
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      flush: true,
    );
    await tmp.rename(file.path);
  }
}

/// Stored OAuth2 token bundle persisted in encrypted form.
class GoogleDriveTokens {
  static const String authModeOAuthPkce = 'oauth-pkce';
  static const String authModeAndroidGis = 'android-gis';

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAtUtc;
  final String? accountEmail;
  final String authMode;

  const GoogleDriveTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAtUtc,
    this.accountEmail,
    this.authMode = authModeOAuthPkce,
  });

  bool get isAndroidGis => authMode == authModeAndroidGis;

  bool isExpiringWithin(Duration margin, {DateTime? nowUtc}) {
    final now = (nowUtc ?? DateTime.now().toUtc());
    return !now.add(margin).isBefore(expiresAtUtc);
  }

  GoogleDriveTokens copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAtUtc,
    String? accountEmail,
    String? authMode,
  }) {
    return GoogleDriveTokens(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAtUtc: expiresAtUtc ?? this.expiresAtUtc,
      accountEmail: accountEmail ?? this.accountEmail,
      authMode: authMode ?? this.authMode,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expiresAtUtc': expiresAtUtc.toUtc().toIso8601String(),
        'authMode': authMode,
        if (accountEmail != null) 'accountEmail': accountEmail,
      };

  static GoogleDriveTokens? fromJson(Map<String, dynamic> json) {
    final access = json['access_token'] as String?;
    final rawRefresh = json['refresh_token'] as String?;
    final expiresStr = json['expiresAtUtc'] as String?;
    final rawAuthMode = (json['authMode'] as String?)?.trim();
    final authMode = (rawAuthMode != null && rawAuthMode.isNotEmpty)
        ? rawAuthMode
        : authModeOAuthPkce;
    final requiresRefreshToken = authMode != authModeAndroidGis;
    if (access == null ||
        access.isEmpty ||
        expiresStr == null ||
        (requiresRefreshToken && (rawRefresh == null || rawRefresh.isEmpty))) {
      return null;
    }
    final expires = DateTime.tryParse(expiresStr)?.toUtc();
    if (expires == null) return null;
    return GoogleDriveTokens(
      accessToken: access,
      refreshToken: rawRefresh ?? '',
      expiresAtUtc: expires,
      accountEmail: json['accountEmail'] as String?,
      authMode: authMode,
    );
  }
}

typedef SecretProtectFn = Future<String?> Function(String plain);
typedef SecretUnprotectFn = Future<String?> Function(String cipherB64);
typedef AndroidNativeAuthorizeFn = Future<Map<String, dynamic>?> Function(
  bool interactive,
);
typedef OpenBrowserFn = Future<void> Function(String url);

/// Manages Google Drive OAuth2 authentication (Android GIS primary with
/// loopback fallback; Desktop loopback PKCE), encrypted credential storage
/// (`<data_root>/gdrive_credentials.dat`), automatic token refresh, and revoke.
class GoogleDriveAuthStore {
  static const String credentialsFileName = 'gdrive_credentials.dat';
  static const Duration refreshMargin = Duration(seconds: 60);
  static const Duration _androidGisTokenLifetime = Duration(minutes: 55);

  final String dataRootDir;
  final SecretProtectFn _protectSecret;
  final SecretUnprotectFn _unprotectSecret;
  final HttpClient Function() _httpClientFactory;
  final String _tokenEndpoint;
  final String _revokeEndpoint;
  final String _aboutEndpoint;
  final AndroidNativeAuthorizeFn? _androidNativeAuthorizeOverride;
  final bool _isAndroid;
  final OpenBrowserFn? _openBrowserOverride;

  GoogleDriveTokens? _tokens;
  Future<String>? _refreshInFlight;

  GoogleDriveAuthStore({
    required this.dataRootDir,
    SecretProtectFn? protectSecret,
    SecretUnprotectFn? unprotectSecret,
    HttpClient Function()? httpClientFactory,
    String tokenEndpoint = kGoogleTokenEndpoint,
    String revokeEndpoint = kGoogleRevokeEndpoint,
    String aboutEndpoint = kGoogleDriveAboutEndpoint,
    AndroidNativeAuthorizeFn? androidNativeAuthorizeOverride,
    bool? isAndroidOverride,
    OpenBrowserFn? openBrowserOverride,
  })  : _protectSecret = protectSecret ?? NativeBridge.instance.protectSecret,
        _unprotectSecret =
            unprotectSecret ?? NativeBridge.instance.unprotectSecret,
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _tokenEndpoint = tokenEndpoint,
        _revokeEndpoint = revokeEndpoint,
        _aboutEndpoint = aboutEndpoint,
        _androidNativeAuthorizeOverride = androidNativeAuthorizeOverride,
        _isAndroid = isAndroidOverride ?? Platform.isAndroid,
        _openBrowserOverride = openBrowserOverride;

  GoogleDriveTokens? get currentTokens => _tokens;
  bool get isConnected => _tokens != null;
  String? get accountEmail => _tokens?.accountEmail;

  File get _credentialsFile =>
      File('$dataRootDir${Platform.pathSeparator}$credentialsFileName');

  /// Loads encrypted credentials from `<data_root>/gdrive_credentials.dat`.
  Future<GoogleDriveTokens?> load() async {
    final file = _credentialsFile;
    if (!file.existsSync()) {
      _tokens = null;
      return null;
    }
    try {
      final cipher = (await file.readAsString()).trim();
      if (cipher.isEmpty) {
        _tokens = null;
        return null;
      }
      final plain = await _unprotectSecret(cipher);
      if (plain == null || plain.isEmpty) {
        _tokens = null;
        return null;
      }
      final decoded = jsonDecode(plain);
      if (decoded is Map<String, dynamic>) {
        _tokens = GoogleDriveTokens.fromJson(decoded);
        return _tokens;
      }
    } catch (_) {
      _tokens = null;
    }
    return _tokens;
  }

  /// Encrypts and persists [tokens] to `<data_root>/gdrive_credentials.dat`.
  Future<void> save(GoogleDriveTokens tokens) async {
    final plain = jsonEncode(tokens.toJson());
    final cipher = await _protectSecret(plain);
    if (cipher == null || cipher.isEmpty) {
      throw const GoogleDriveAuthException(
        'Camada de proteção nativa indisponível para salvar credenciais do Google Drive.',
      );
    }
    final dir = Directory(dataRootDir);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final file = _credentialsFile;
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(cipher, flush: true);
    await tmp.rename(file.path);
    _tokens = tokens;
  }

  /// Runs platform Google Drive authentication:
  /// - Android Layer 1 (Primary): native Google Identity Services (`authorizeDrive`).
  /// - Android Layer 2 (Fallback): ephemeral loopback HTTP server when Play Services
  ///   is unavailable (`PLAY_SERVICES_UNAVAILABLE` / `MissingPluginException`).
  /// - Desktop: ephemeral loopback HTTP server with PKCE.
  Future<GoogleDriveTokens> authenticate({
    Duration timeout = const Duration(minutes: 3),
  }) async {
    if (_isAndroid) {
      try {
        return await _authenticateAndroidGis(timeout: timeout);
      } on PlatformException catch (e) {
        if (e.code == 'PLAY_SERVICES_UNAVAILABLE') {
          final config = await GoogleDriveOAuthConfig.load(dataRootDir);
          if (config.desktopClientId.isEmpty) {
            throw const GoogleDriveMissingConfigException();
          }
          return _authenticateLoopback(
            clientId: config.desktopClientId,
            clientSecret: config.desktopClientSecret,
            timeout: timeout,
            launchViaAndroidChannel: true,
          );
        }
        if (e.code == 'CANCELLED') {
          throw const GoogleDriveAuthException('Autenticação cancelada.');
        }
        throw GoogleDriveAuthException(
          e.message ?? 'Falha na autorização Google Drive (${e.code}).',
        );
      } on MissingPluginException {
        final config = await GoogleDriveOAuthConfig.load(dataRootDir);
        if (config.desktopClientId.isEmpty) {
          throw const GoogleDriveMissingConfigException();
        }
        return _authenticateLoopback(
          clientId: config.desktopClientId,
          clientSecret: config.desktopClientSecret,
          timeout: timeout,
          launchViaAndroidChannel: true,
        );
      }
    }

    final config = await GoogleDriveOAuthConfig.load(dataRootDir);
    final clientId = config.desktopClientId;
    final clientSecret = config.desktopClientSecret;
    if (clientId.isEmpty) {
      throw const GoogleDriveMissingConfigException();
    }

    return _authenticateLoopback(
      clientId: clientId,
      clientSecret: clientSecret,
      timeout: timeout,
      launchViaAndroidChannel: false,
    );
  }

  Future<Map<String, dynamic>?> _invokeAndroidAuthorize({
    required bool interactive,
  }) {
    final override = _androidNativeAuthorizeOverride;
    if (override != null) {
      return override(interactive);
    }
    return _kAndroidAuthChannel.invokeMapMethod<String, dynamic>(
      'authorizeDrive',
      <String, dynamic>{'interactive': interactive},
    );
  }

  Future<GoogleDriveTokens> _authenticateAndroidGis({
    required Duration timeout,
  }) async {
    final response = await _invokeAndroidAuthorize(interactive: true).timeout(
      timeout,
      onTimeout: () => throw const GoogleDriveAuthException(
        'Tempo esgotado aguardando autorização do Google Play Services.',
      ),
    );
    final accessToken = response?['accessToken'] as String?;
    if (accessToken == null || accessToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Autorização nativa do Google Drive retornou sem access_token.',
      );
    }
    var email = response?['accountEmail'] as String?;
    if (email == null || email.isEmpty) {
      email = await _fetchAccountEmailBestEffort(accessToken);
    }
    final tokens = GoogleDriveTokens(
      accessToken: accessToken,
      refreshToken: '',
      expiresAtUtc: DateTime.now().toUtc().add(_androidGisTokenLifetime),
      accountEmail: email,
      authMode: GoogleDriveTokens.authModeAndroidGis,
    );
    await save(tokens);
    return tokens;
  }

  Future<GoogleDriveTokens> _authenticateLoopback({
    required String clientId,
    required String clientSecret,
    required Duration timeout,
    required bool launchViaAndroidChannel,
  }) async {
    final verifier = generateCodeVerifier();
    final challenge = computeS256Challenge(verifier);
    final state = generateState();

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirectUri = 'http://127.0.0.1:${server.port}/callback';
    final authUrl = _buildAuthUri(
      clientId: clientId,
      redirectUri: redirectUri,
      codeChallenge: challenge,
      state: state,
    ).toString();

    final completer = Completer<String>();
    final sub = server.listen((HttpRequest request) async {
      if (request.uri.path != '/callback') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      try {
        final code = _extractValidatedCode(request.uri, state);
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.html;
        request.response.write(_kSuccessHtmlPage);
        await request.response.close();
        if (!completer.isCompleted) {
          completer.complete(code);
        }
      } catch (e) {
        request.response.statusCode = HttpStatus.badRequest;
        request.response.headers.contentType = ContentType.html;
        request.response.write(_kErrorHtmlPage);
        await request.response.close();
        if (!completer.isCompleted) {
          completer.completeError(e);
        }
      }
    });

    try {
      if (_openBrowserOverride != null) {
        await _openBrowserOverride(authUrl);
      } else if (launchViaAndroidChannel) {
        unawaited(
          _kAndroidAuthChannel.invokeMethod<String>(
            'launchOAuthUrl',
            <String, dynamic>{'url': authUrl},
          ).then<void>(
            (_) {},
            onError: (Object err) {
              if (!completer.isCompleted) {
                completer.completeError(
                  GoogleDriveAuthException(
                    'Não foi possível abrir o navegador para autenticação: $err',
                  ),
                );
              }
            },
          ),
        );
      } else {
        await _openSystemBrowser(authUrl);
      }

      final code = await completer.future.timeout(
        timeout,
        onTimeout: () => throw const GoogleDriveAuthException(
          'Tempo esgotado aguardando autorização no navegador.',
        ),
      );
      final tokens = await _exchangeCodeForTokens(
        clientId: clientId,
        clientSecret: clientSecret,
        code: code,
        codeVerifier: verifier,
        redirectUri: redirectUri,
      );
      await save(tokens);
      return tokens;
    } finally {
      await sub.cancel();
      await server.close(force: true);
    }
  }

  /// Returns a valid access token, automatically refreshing 60s before expiry.
  Future<String> getValidAccessToken() async {
    final current = _tokens ?? await load();
    if (current == null) {
      throw const GoogleDriveAuthException('Google Drive não está conectado.');
    }
    if (!current.isExpiringWithin(refreshMargin)) {
      return current.accessToken;
    }
    return _refreshInFlight ??= _refreshAccessToken(current).whenComplete(() {
      _refreshInFlight = null;
    });
  }

  /// Revokes the token at Google's revoke endpoint and deletes local credentials.
  Future<void> disconnect() async {
    final existing = _tokens ?? await load();
    if (existing != null) {
      final tokenToRevoke = existing.refreshToken.isNotEmpty
          ? existing.refreshToken
          : existing.accessToken;
      await _revokeTokenBestEffort(tokenToRevoke);
    }
    _tokens = null;
    final file = _credentialsFile;
    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  Uri _buildAuthUri({
    required String clientId,
    required String redirectUri,
    required String codeChallenge,
    required String state,
  }) {
    return Uri.parse(kGoogleAuthEndpoint).replace(
      queryParameters: <String, String>{
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': kGoogleDriveScope,
        'code_challenge': codeChallenge,
        'code_challenge_method': 'S256',
        'state': state,
        'access_type': 'offline',
        'prompt': 'consent',
      },
    );
  }

  String _extractValidatedCode(Uri callbackUri, String expectedState) {
    final error = callbackUri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      throw GoogleDriveAuthException('Autorização negada pelo Google: $error');
    }
    final returnedState = callbackUri.queryParameters['state'];
    if (returnedState != expectedState) {
      throw const GoogleDriveAuthException(
        'Parâmetro state inválido na resposta OAuth2 (proteção CSRF).',
      );
    }
    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw const GoogleDriveAuthException(
        'Código de autorização ausente no retorno OAuth2.',
      );
    }
    return code;
  }

  Future<GoogleDriveTokens> _exchangeCodeForTokens({
    required String clientId,
    String clientSecret = '',
    required String code,
    required String codeVerifier,
    required String redirectUri,
  }) async {
    final json = await _postForm(_tokenEndpoint, <String, String>{
      'client_id': clientId,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
      'code': code,
      'code_verifier': codeVerifier,
      'redirect_uri': redirectUri,
      'grant_type': 'authorization_code',
    });

    final accessToken = json['access_token'] as String?;
    final refreshToken = json['refresh_token'] as String?;
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    if (accessToken == null || accessToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Resposta OAuth2 sem access_token.',
      );
    }
    if (refreshToken == null || refreshToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Resposta OAuth2 sem refresh_token.',
      );
    }

    final email = await _fetchAccountEmailBestEffort(accessToken);
    return GoogleDriveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAtUtc: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
      accountEmail: email,
    );
  }

  Future<String> _refreshAccessToken(GoogleDriveTokens current) async {
    if (current.isAndroidGis) {
      try {
        final response = await _invokeAndroidAuthorize(interactive: false);
        final accessToken = response?['accessToken'] as String?;
        if (accessToken == null || accessToken.isEmpty) {
          throw const GoogleDriveAuthException(
            'Falha ao renovar access_token do Google Drive via Google Play Services.',
          );
        }
        final refreshed = current.copyWith(
          accessToken: accessToken,
          expiresAtUtc: DateTime.now().toUtc().add(_androidGisTokenLifetime),
          accountEmail:
              (response?['accountEmail'] as String?) ?? current.accountEmail,
          authMode: GoogleDriveTokens.authModeAndroidGis,
        );
        await save(refreshed);
        return refreshed.accessToken;
      } on PlatformException catch (e) {
        if (e.code == 'RESOLUTION_REQUIRED') {
          throw const GoogleDriveAuthException(
            'Sessão do Google Drive expirada. Reconecte sua conta nas configurações.',
          );
        }
        throw GoogleDriveAuthException(
          e.message ??
              'Falha ao renovar token do Google Drive (${e.code}).',
        );
      } on MissingPluginException {
        throw const GoogleDriveAuthException(
          'Google Play Services indisponível para renovar a sessão do Google Drive.',
        );
      }
    }

    final config = await GoogleDriveOAuthConfig.load(dataRootDir);
    final useDesktopCreds = config.desktopClientId.isNotEmpty;
    final clientId =
        useDesktopCreds ? config.desktopClientId : config.currentPlatformClientId;
    final clientSecret = useDesktopCreds
        ? config.desktopClientSecret
        : config.currentPlatformClientSecret;
    if (clientId.isEmpty) {
      throw const GoogleDriveMissingConfigException();
    }

    final json = await _postForm(_tokenEndpoint, <String, String>{
      'client_id': clientId,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
      'refresh_token': current.refreshToken,
      'grant_type': 'refresh_token',
    });

    final accessToken = json['access_token'] as String?;
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    if (accessToken == null || accessToken.isEmpty) {
      throw const GoogleDriveAuthException(
        'Falha ao renovar access_token do Google Drive.',
      );
    }

    final refreshed = current.copyWith(
      accessToken: accessToken,
      refreshToken: (json['refresh_token'] as String?) ?? current.refreshToken,
      expiresAtUtc: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
    );
    await save(refreshed);
    return refreshed.accessToken;
  }

  Future<String?> _fetchAccountEmailBestEffort(String accessToken) async {
    final client = _httpClientFactory();
    try {
      final req = await client.getUrl(Uri.parse(_aboutEndpoint));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
      final res = await req.close().timeout(const Duration(seconds: 8));
      final body = await utf8.decodeStream(res);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          final user = decoded['user'];
          if (user is Map) {
            final email = user['emailAddress'] as String?;
            if (email != null && email.isNotEmpty) return email;
          }
        }
      }
    } catch (_) {
      // Optional display metadata; never fail authentication on this.
    } finally {
      client.close(force: true);
    }
    return null;
  }

  Future<void> _revokeTokenBestEffort(String token) async {
    final client = _httpClientFactory();
    try {
      final req = await client.postUrl(Uri.parse(_revokeEndpoint));
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      req.write(Uri(queryParameters: <String, String>{'token': token}).query);
      final res = await req.close().timeout(const Duration(seconds: 8));
      await res.drain<void>();
    } catch (_) {
      // Best effort: local credentials are still deleted when offline.
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _postForm(
    String url,
    Map<String, String> fields,
  ) async {
    final client = _httpClientFactory();
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      req.write(Uri(queryParameters: fields).query);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await utf8.decodeStream(res);
      final decoded = body.trim().isNotEmpty ? jsonDecode(body) : <String, dynamic>{};
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final errMsg = decoded is Map
            ? (decoded['error_description'] ?? decoded['error'] ?? body)
                .toString()
            : body;
        throw GoogleDriveAuthException(errMsg, statusCode: res.statusCode);
      }
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      throw const GoogleDriveAuthException('Resposta OAuth2 inesperada.');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _openSystemBrowser(String url) async {
    if (Platform.isWindows) {
      // rundll32 url.dll,FileProtocolHandler invokes ShellExecute directly
      // without cmd.exe interpreting '&' query separators as shell operators.
      await Process.start(
        'rundll32',
        <String>['url.dll,FileProtocolHandler', url],
      );
    } else if (Platform.isMacOS) {
      await Process.start('open', <String>[url]);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', <String>[url]);
    }
  }
}

const String _kSuccessHtmlPage = '''
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8">
  <title>Universal_Emu — Google Drive Conectado</title>
  <style>
    body { font-family: system-ui, sans-serif; background: #10131a; color: #f3f5f8;
           display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; }
    .card { background: #181d27; border: 1px solid #2b3345; border-radius: 14px;
            padding: 32px 36px; max-width: 420px; text-align: center; }
    h1 { font-size: 20px; margin: 0 0 10px; color: #7ce38b; }
    p { font-size: 14px; color: #b7c0d0; margin: 0; line-height: 1.5; }
  </style>
</head>
<body>
  <div class="card">
    <h1>Google Drive conectado!</h1>
    <p>A autorização foi concluída com sucesso. Você já pode fechar esta aba e voltar ao Universal_Emu.</p>
  </div>
</body>
</html>
''';

const String _kErrorHtmlPage = '''
<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8">
  <title>Universal_Emu — Falha na Autorização</title>
  <style>
    body { font-family: system-ui, sans-serif; background: #10131a; color: #f3f5f8;
           display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; }
    .card { background: #181d27; border: 1px solid #4a262c; border-radius: 14px;
            padding: 32px 36px; max-width: 420px; text-align: center; }
    h1 { font-size: 20px; margin: 0 0 10px; color: #ff7b82; }
    p { font-size: 14px; color: #b7c0d0; margin: 0; line-height: 1.5; }
  </style>
</head>
<body>
  <div class="card">
    <h1>Não foi possível concluir a autorização</h1>
    <p>Feche esta aba e tente conectar novamente no Universal_Emu.</p>
  </div>
</body>
</html>
''';
