import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;

import '../bridge/native_bridge.dart';
import 'google_drive_auth_models.dart';

export 'google_drive_auth_models.dart';

const MethodChannel _kAndroidAuthChannel =
    MethodChannel('universal_emu/android');

/// Manages Google Drive OAuth2 authentication (Android GIS primary with
/// loopback fallback; Desktop loopback PKCE), encrypted credential storage
/// (`<data_root>/gdrive_credentials.dat`), automatic token refresh, and revoke.
class GoogleDriveAuthStore {
  static const String credentialsFileName = 'gdrive_credentials.dat';
  static const Duration refreshMargin = Duration(seconds: 60);
  static const Duration _androidGisTokenLifetime = Duration(minutes: 55);

  final String? _fixedDataRootDir;
  final String Function()? _dataRootDirProvider;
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
    String? dataRootDir,
    String Function()? dataRootDirProvider,
    SecretProtectFn? protectSecret,
    SecretUnprotectFn? unprotectSecret,
    HttpClient Function()? httpClientFactory,
    String tokenEndpoint = kGoogleTokenEndpoint,
    String revokeEndpoint = kGoogleRevokeEndpoint,
    String aboutEndpoint = kGoogleDriveAboutEndpoint,
    AndroidNativeAuthorizeFn? androidNativeAuthorizeOverride,
    bool? isAndroidOverride,
    OpenBrowserFn? openBrowserOverride,
  })  : assert(
          dataRootDir != null || dataRootDirProvider != null,
          'Either dataRootDir or dataRootDirProvider must be supplied.',
        ),
        _fixedDataRootDir = dataRootDir,
        _dataRootDirProvider = dataRootDirProvider,
        _protectSecret = protectSecret ?? NativeBridge.instance.protectSecret,
        _unprotectSecret =
            unprotectSecret ?? NativeBridge.instance.unprotectSecret,
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _tokenEndpoint = tokenEndpoint,
        _revokeEndpoint = revokeEndpoint,
        _aboutEndpoint = aboutEndpoint,
        _androidNativeAuthorizeOverride = androidNativeAuthorizeOverride,
        _isAndroid = isAndroidOverride ?? Platform.isAndroid,
        _openBrowserOverride = openBrowserOverride;

  String get dataRootDir => _dataRootDirProvider != null
      ? _dataRootDirProvider()
      : _fixedDataRootDir!;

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
        if (e.code == 'CANCELLED') {
          throw const GoogleDriveAuthException('Autenticação cancelada.');
        }
        // Fallback automatically to RFC 8252 loopback OAuth whenever GIS is
        // unavailable or lacks a registered Android SHA-1 OAuth client.
        final config = await GoogleDriveOAuthConfig.load(dataRootDir);
        if (config.desktopClientId.isNotEmpty) {
          return _authenticateLoopback(
            clientId: config.desktopClientId,
            clientSecret: config.desktopClientSecret,
            timeout: timeout,
            launchViaAndroidChannel: true,
          );
        }
        if (e.code == 'PLAY_SERVICES_UNAVAILABLE') {
          throw const GoogleDriveMissingConfigException();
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
      throw const GoogleDriveAuthException(
        'Google Drive não está conectado.',
        statusCode: 401,
      );
    }
    if (!current.isExpiringWithin(refreshMargin)) {
      return current.accessToken;
    }
    return _refreshInFlight ??= _refreshAccessToken(current).whenComplete(() {
      _refreshInFlight = null;
    });
  }

  /// Forces an immediate token refresh when Google Drive returns HTTP 401
  /// (e.g. early access token invalidation or Android GIS token rotation).
  Future<String> forceRefreshAccessToken() async {
    final current = _tokens ?? await load();
    if (current == null) {
      throw const GoogleDriveAuthException(
        'Google Drive não está conectado.',
        statusCode: 401,
      );
    }
    return _refreshInFlight ??= _refreshAccessToken(current).whenComplete(() {
      _refreshInFlight = null;
    });
  }

  /// Clears dead/expired credentials locally without calling network revoke.
  Future<void> clearExpiredCredentials() async {
    _tokens = null;
    final file = _credentialsFile;
    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (_) {}
    }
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
