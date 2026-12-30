import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'cloud_sync_manifest.dart';

const String kGoogleDriveScope = 'https://www.googleapis.com/auth/drive.file';
const String kGoogleAuthEndpoint =
    'https://accounts.google.com/o/oauth2/v2/auth';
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

  /// True when the stored OAuth session/refresh token was permanently expired
  /// or revoked by Google (e.g. `invalid_grant` or `RESOLUTION_REQUIRED`) and
  /// requires interactive reconnection.
  bool get isSessionExpired {
    if (statusCode == 401) return true;
    final lower = message.toLowerCase();
    return lower.contains('invalid_grant') ||
        lower.contains('expired or revoked') ||
        lower.contains('sessão do google drive expirada') ||
        lower.contains('resolution_required') ||
        lower.contains('unauthorized_client');
  }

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
