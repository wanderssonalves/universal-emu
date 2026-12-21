import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../bridge/native_bridge.dart';

/// Armazena credenciais do RetroAchievements fora de `profile.json`, em
/// `ra_credentials.dat` com envelope versionado protegido por DPAPI (Windows)
/// ou Android Keystore AES-GCM (v2), com migração transparente de v1 (`xor-b64-v1`)
/// e fallback v1 apenas quando a criptografia nativa estiver indisponível.
class RaCredentialStore {
  static const String fileName = 'ra_credentials.dat';
  static const int envelopeVersion = 1;
  static const int envelopeVersionV2 = 2;
  static const String algorithm = 'xor-b64-v1';
  static const String algorithmWindowsV2 = 'dpapi-v2';
  static const String algorithmAndroidV2 = 'android-keystore-aesgcm-v2';

  static final Uint8List _appKey = Uint8List.fromList(
    utf8.encode('UniversalEmu::RA::CredentialStore::v1::KeyMaterial'),
  );

  final String Function() _dirProvider;
  final Future<String?> Function(String plain) _protectSecret;
  final Future<String?> Function(String cipherB64) _unprotectSecret;
  final String Function() _v2AlgorithmProvider;

  RaCredentialStore({
    String Function()? dirProvider,
    Future<String?> Function(String plain)? protectSecret,
    Future<String?> Function(String cipherB64)? unprotectSecret,
    String Function()? v2AlgorithmProvider,
  })  : _dirProvider = dirProvider ?? (() => NativeBridge.instance.dataRootDir),
        _protectSecret = protectSecret ??
            ((plain) => NativeBridge.instance.protectSecret(plain)),
        _unprotectSecret = unprotectSecret ??
            ((cipher) => NativeBridge.instance.unprotectSecret(cipher)),
        _v2AlgorithmProvider = v2AlgorithmProvider ?? _defaultV2Algorithm;

  static String _defaultV2Algorithm() {
    if (kIsWeb) return algorithm;
    if (Platform.isAndroid) return algorithmAndroidV2;
    return algorithmWindowsV2;
  }

  File get _file => File('${_dirProvider()}${Platform.pathSeparator}$fileName');

  static Uint8List _xorBytes(Uint8List input, Uint8List salt) {
    final out = Uint8List(input.length);
    var state = 0x9E3779B9;
    for (final b in salt) {
      state = ((state * 31) ^ b) & 0xFFFFFFFF;
    }
    for (var i = 0; i < input.length; i++) {
      final k = _appKey[i % _appKey.length];
      final s = salt[i % salt.length];
      state = ((state * 1664525 + 1013904223) ^ k ^ s) & 0xFFFFFFFF;
      final mask = (state >> 16) & 0xFF;
      out[i] = input[i] ^ mask;
    }
    return out;
  }

  static ({String? username, String token})? _parseInnerJson(String plainJson) {
    try {
      final inner = jsonDecode(plainJson);
      if (inner is! Map<String, dynamic>) return null;
      final token = inner['token'] as String?;
      if (token == null || token.isEmpty) return null;
      final rawUsername = inner['username'];
      if (rawUsername != null && rawUsername is! String) return null;
      return (username: rawUsername as String?, token: token);
    } catch (_) {
      return null;
    }
  }

  static String encodeEnvelope({String? username, required String token}) {
    final rng = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    final plain = Uint8List.fromList(
      utf8.encode(jsonEncode(<String, dynamic>{
        'username': username,
        'token': token,
      })),
    );
    final obfuscated = _xorBytes(plain, salt);
    return jsonEncode(<String, dynamic>{
      'v': envelopeVersion,
      'alg': algorithm,
      'salt': base64Encode(salt),
      'payload': base64Encode(obfuscated),
    });
  }

  static ({String? username, String token})? decodeEnvelope(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['v'] != envelopeVersion) return null;
      if (decoded['alg'] != algorithm) return null;
      final saltB64 = decoded['salt'] as String?;
      final payloadB64 = decoded['payload'] as String?;
      if (saltB64 == null || payloadB64 == null) return null;
      final salt = Uint8List.fromList(base64Decode(saltB64));
      final payload = Uint8List.fromList(base64Decode(payloadB64));
      if (salt.isEmpty || payload.isEmpty) return null;
      final plainBytes = _xorBytes(payload, salt);
      return _parseInnerJson(utf8.decode(plainBytes));
    } catch (_) {
      return null;
    }
  }

  Future<void> _atomicWriteEnvelope(String envelope) async {
    final file = _file;
    final dir = file.parent;
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(envelope, flush: true);
    try {
      await tmp.rename(file.path);
    } catch (_) {
      await file.writeAsString(envelope, flush: true);
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
    }
  }

  Future<String?> _tryEncodeV2({String? username, required String token}) async {
    try {
      final plain = jsonEncode(<String, dynamic>{
        'username': username,
        'token': token,
      });
      final cipherB64 = await _protectSecret(plain);
      if (cipherB64 == null || cipherB64.isEmpty) return null;
      return jsonEncode(<String, dynamic>{
        'v': envelopeVersionV2,
        'alg': _v2AlgorithmProvider(),
        'payload': cipherB64,
      });
    } catch (_) {
      return null;
    }
  }

  Future<({String? username, String token})?> read() async {
    if (kIsWeb) return null;
    try {
      final file = _file;
      if (!file.existsSync()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

      final version = decoded['v'];
      if (version == envelopeVersionV2) {
        final alg = decoded['alg'] as String?;
        if (alg != algorithmWindowsV2 && alg != algorithmAndroidV2) {
          return null;
        }
        final payload = decoded['payload'] as String?;
        if (payload == null || payload.isEmpty) return null;
        final plain = await _unprotectSecret(payload);
        if (plain == null || plain.isEmpty) return null;
        return _parseInnerJson(plain);
      }

      if (version == envelopeVersion) {
        final creds = decodeEnvelope(raw);
        if (creds == null) return null;
        // Migração transparente v1 -> v2 quando a criptografia nativa estiver disponível.
        final v2Envelope = await _tryEncodeV2(
          username: creds.username,
          token: creds.token,
        );
        if (v2Envelope != null) {
          try {
            await _atomicWriteEnvelope(v2Envelope);
          } catch (_) {}
        }
        return creds;
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> write({String? username, required String token}) async {
    if (kIsWeb) return;
    final v2Envelope = await _tryEncodeV2(username: username, token: token);
    final envelope =
        v2Envelope ?? encodeEnvelope(username: username, token: token);
    await _atomicWriteEnvelope(envelope);
  }

  Future<void> clear() async {
    if (kIsWeb) return;
    try {
      final file = _file;
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

class UnlockedAchievementRecord {
  final int id;
  final String title;
  final String description;
  final int points;
  final bool hardcore;
  final String gameTitle;
  final DateTime unlockedAt;

  const UnlockedAchievementRecord({
    required this.id,
    required this.title,
    this.description = '',
    required this.points,
    required this.hardcore,
    this.gameTitle = '',
    required this.unlockedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'points': points,
        'hardcore': hardcore,
        'gameTitle': gameTitle,
        'unlockedAt': unlockedAt.toIso8601String(),
      };

  factory UnlockedAchievementRecord.fromJson(Map<String, dynamic> m) =>
      UnlockedAchievementRecord(
        id: (m['id'] as int?) ?? 0,
        title: (m['title'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        points: (m['points'] as int?) ?? 0,
        hardcore: (m['hardcore'] as bool?) ?? false,
        gameTitle: (m['gameTitle'] as String?) ?? '',
        unlockedAt: DateTime.tryParse((m['unlockedAt'] as String?) ?? '') ??
            DateTime.now(),
      );
}

class XpLogEntry {
  final String title;
  final int xp;
  final String kind;
  final DateTime timestamp;

  const XpLogEntry({
    required this.title,
    required this.xp,
    required this.kind,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'xp': xp,
        'kind': kind,
        'timestamp': timestamp.toIso8601String(),
      };

  factory XpLogEntry.fromJson(Map<String, dynamic> m) => XpLogEntry(
        title: (m['title'] as String?) ?? '',
        xp: (m['xp'] as int?) ?? 0,
        kind: (m['kind'] as String?) ?? 'xp',
        timestamp: DateTime.tryParse((m['timestamp'] as String?) ?? '') ??
            DateTime.now(),
      );
}

class LevelProgress {
  final int level;
  final int totalXp;
  final int xpIntoLevel;
  final int xpForNextLevel;

  const LevelProgress({
    required this.level,
    required this.totalXp,
    required this.xpIntoLevel,
    required this.xpForNextLevel,
  });

  double get fraction =>
      xpForNextLevel <= 0 ? 0.0 : (xpIntoLevel / xpForNextLevel).clamp(0.0, 1.0);
}

class PlayerProfileStore extends ChangeNotifier {
  static const String defaultDisplayName = 'Jogador';

  final Future<String?> Function() _loadProfileJson;
  final Future<void> Function(String json) _saveProfileJson;
  final RaCredentialStore _credentialStore;
  final void Function(bool enabled) _setHardcoreNative;
  final void Function() _logoutNative;
  final Future<({Map<String, dynamic>? user, String? error})> Function(
    String username,
    String token,
  ) _raLoginToken;

  PlayerProfileStore._({
    Future<String?> Function()? loadProfileJson,
    Future<void> Function(String json)? saveProfileJson,
    RaCredentialStore? credentialStore,
    void Function(bool enabled)? setHardcoreNative,
    void Function()? logoutNative,
    Future<({Map<String, dynamic>? user, String? error})> Function(
      String username,
      String token,
    )? raLoginToken,
  })  : _loadProfileJson =
            loadProfileJson ?? (() => NativeBridge.instance.loadProfileJson()),
        _saveProfileJson = saveProfileJson ??
            ((json) => NativeBridge.instance.saveProfileJson(json)),
        _credentialStore = credentialStore ?? RaCredentialStore(),
        _setHardcoreNative = setHardcoreNative ??
            ((enabled) => NativeBridge.instance.raSetHardcore(enabled)),
        _logoutNative =
            logoutNative ?? (() => NativeBridge.instance.raLogout()),
        _raLoginToken = raLoginToken ??
            ((username, token) =>
                NativeBridge.instance.raLoginToken(username, token));

  @visibleForTesting
  factory PlayerProfileStore.forTesting({
    required Future<String?> Function() loadProfileJson,
    required Future<void> Function(String json) saveProfileJson,
    required RaCredentialStore credentialStore,
    void Function(bool enabled)? setHardcoreNative,
    void Function()? logoutNative,
    Future<({Map<String, dynamic>? user, String? error})> Function(
      String username,
      String token,
    )? raLoginToken,
  }) =>
      PlayerProfileStore._(
        loadProfileJson: loadProfileJson,
        saveProfileJson: saveProfileJson,
        credentialStore: credentialStore,
        setHardcoreNative: setHardcoreNative ?? (_) {},
        logoutNative: logoutNative ?? () {},
        raLoginToken: raLoginToken ??
            (_, __) async => (user: null, error: 'offline-test'),
      );

  static final PlayerProfileStore instance = PlayerProfileStore._();

  String displayName = defaultDisplayName;
  String bio = 'Colecionador Retrô';
  String favoriteSystem = 'Game Boy Advance';
  String? avatarPath;
  int totalXp = 0;
  int pendingPlaySeconds = 0;

  String? raUsername;
  String? raToken;
  String? raAvatarUrl;
  int raScore = 0;
  int raScoreCasual = 0;
  bool raHardcore = true;
  bool raConnected = false;
  bool raConnecting = false;
  String? raError;

  final Set<int> unlockedRaIds = <int>{};
  final Set<String> unlockedMilestones = <String>{};
  final List<XpLogEntry> recentLog = <XpLogEntry>[];
  final List<UnlockedAchievementRecord> unlockedAchievements =
      <UnlockedAchievementRecord>[];

  static LevelProgress computeLevel(int xp) {
    var level = 1;
    var remaining = xp < 0 ? 0 : xp;
    while (true) {
      final needed = 100 + (level - 1) * 50;
      if (remaining < needed) {
        return LevelProgress(
          level: level,
          totalXp: xp,
          xpIntoLevel: remaining,
          xpForNextLevel: needed,
        );
      }
      remaining -= needed;
      level++;
    }
  }

  LevelProgress get levelProgress => computeLevel(totalXp);

  Future<void> load() async {
    var needsMigrationSave = false;
    String? legacyToken;

    try {
      final raw = await _loadProfileJson();
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        displayName = (m['displayName'] as String?) ?? defaultDisplayName;
        bio = (m['bio'] as String?) ?? 'Colecionador Retrô';
        favoriteSystem = (m['favoriteSystem'] as String?) ?? 'Game Boy Advance';
        avatarPath = m['avatarPath'] as String?;
        totalXp = (m['totalXp'] as int?) ?? 0;
        pendingPlaySeconds = (m['pendingPlaySeconds'] as int?) ?? 0;
        raUsername = m['raUsername'] as String?;
        raAvatarUrl = m['raAvatarUrl'] as String?;
        raScore = (m['raScore'] as int?) ?? 0;
        raScoreCasual = (m['raScoreCasual'] as int?) ?? 0;
        raHardcore = (m['raHardcore'] as bool?) ?? true;

        if (m.containsKey('raToken')) {
          final rawLegacy = m['raToken'] as String?;
          if (rawLegacy != null && rawLegacy.isNotEmpty) {
            legacyToken = rawLegacy;
          }
          needsMigrationSave = true;
        }

        unlockedRaIds
          ..clear()
          ..addAll(((m['unlockedRaIds'] as List<dynamic>?) ?? const [])
              .whereType<int>());
        unlockedMilestones
          ..clear()
          ..addAll(((m['unlockedMilestones'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString()));
        recentLog
          ..clear()
          ..addAll(((m['recentLog'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(XpLogEntry.fromJson));
        unlockedAchievements
          ..clear()
          ..addAll(((m['unlockedAchievements'] as List<dynamic>?) ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(UnlockedAchievementRecord.fromJson));
      }
    } catch (_) {}

    final storedCreds = await _credentialStore.read();
    if (storedCreds != null) {
      raToken = storedCreds.token;
      if ((raUsername == null || raUsername!.isEmpty) &&
          storedCreds.username != null &&
          storedCreds.username!.isNotEmpty) {
        raUsername = storedCreds.username;
      }
    } else if (legacyToken != null) {
      raToken = legacyToken;
    } else {
      raToken = null;
    }

    if (needsMigrationSave) {
      await save();
    }

    _setHardcoreNative(raHardcore);
    notifyListeners();

    if (raUsername != null &&
        raUsername!.isNotEmpty &&
        raToken != null &&
        raToken!.isNotEmpty) {
      await _reconnectWithSavedToken();
    }
  }

  Future<void> _reconnectWithSavedToken() async {
    raConnecting = true;
    raError = null;
    notifyListeners();

    final res = await _raLoginToken(raUsername!, raToken!);
    raConnecting = false;
    if (res.user != null) {
      _applyRaUser(res.user!);
      raConnected = true;
      await save();
    } else {
      raConnected = false;
      raError = res.error;
    }
    notifyListeners();
  }

  Future<String?> loginRetroAchievements(String username, String password) async {
    raConnecting = true;
    raError = null;
    notifyListeners();

    final res = await NativeBridge.instance.raLoginPassword(username.trim(), password);
    raConnecting = false;
    if (res.user != null) {
      _applyRaUser(res.user!);
      raConnected = true;
      _grantMilestone('ra_connected', 'Conta RetroAchievements conectada', 50);
      await save();
      notifyListeners();
      return null;
    } else {
      raConnected = false;
      raError = res.error ?? 'Falha ao autenticar no RetroAchievements';
      notifyListeners();
      return raError;
    }
  }

  Future<void> logoutRetroAchievements() async {
    _logoutNative();
    raUsername = null;
    raToken = null;
    raScore = 0;
    raScoreCasual = 0;
    raConnected = false;
    raError = null;
    await save();
    notifyListeners();
  }

  void _applyRaUser(Map<String, dynamic> user) {
    raUsername = (user['username'] as String?) ?? raUsername;
    final tok = user['token'] as String?;
    if (tok != null && tok.isNotEmpty) {
      raToken = tok;
    }
    raScore = (user['score'] as int?) ?? raScore;
    raScoreCasual = (user['scoreCasual'] as int?) ?? raScoreCasual;
    final avatar = user['avatarUrl'] as String?;
    if (avatar != null && avatar.isNotEmpty) {
      raAvatarUrl = avatar;
    }
    if (displayName == defaultDisplayName &&
        (user['displayName'] as String?)?.isNotEmpty == true) {
      displayName = user['displayName'] as String;
    }
  }

  Future<void> setAvatarPath(String? path) async {
    if (path != null && path.isNotEmpty && !kIsWeb) {
      try {
        final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')) : '.png';
        final dest = '${NativeBridge.instance.dataRootDir}${Platform.pathSeparator}avatar$ext';
        await File(path).copy(dest);
        avatarPath = dest;
      } catch (_) {
        avatarPath = path;
      }
    } else {
      avatarPath = null;
    }
    await save();
    notifyListeners();
  }

  Future<void> updateProfileDetails({
    String? name,
    String? newBio,
    String? newFavoriteSystem,
  }) async {
    if (name != null && name.trim().isNotEmpty) {
      displayName = name.trim();
    }
    if (newBio != null) {
      bio = newBio.trim().isEmpty ? 'Colecionador Retrô' : newBio.trim();
    }
    if (newFavoriteSystem != null && newFavoriteSystem.trim().isNotEmpty) {
      favoriteSystem = newFavoriteSystem.trim();
    }
    await save();
    notifyListeners();
  }

  Future<void> setHardcore(bool enabled) async {
    raHardcore = enabled;
    _setHardcoreNative(enabled);
    await save();
    notifyListeners();
  }

  Future<void> setDisplayName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    displayName = trimmed;
    await save();
    notifyListeners();
  }

  /// Concede XP por tempo jogado (10 XP por minuto completo). Retorna XP ganho nesta sessão.
  Future<int> awardPlaytimeXp(int sessionSeconds, {int totalPlaySeconds = 0}) async {
    if (sessionSeconds <= 0) return 0;
    pendingPlaySeconds += sessionSeconds;
    final fullMinutes = pendingPlaySeconds ~/ 60;
    pendingPlaySeconds = pendingPlaySeconds % 60;

    var gained = 0;
    if (fullMinutes > 0) {
      final playXp = fullMinutes * 10;
      gained += playXp;
      _addXp(playXp, 'Tempo de jogo (${fullMinutes}min)', 'playtime');
    }
    if (_grantMilestone('first_play', 'Primeira Partida', 50)) {
      gained += 50;
    }
    if (totalPlaySeconds >= 600 &&
        _grantMilestone('play_10m', 'Aquecendo os Controles (10min)', 75)) {
      gained += 75;
    }
    if (totalPlaySeconds >= 3600 &&
        _grantMilestone('play_1h', 'Maratonista (1h jogada)', 200)) {
      gained += 200;
    }
    await save();
    notifyListeners();
    return gained;
  }

  /// Concede XP real ao desbloquear conquista do RetroAchievements.
  /// Retorna o XP ganho (0 se já havia sido contabilizada).
  Future<int> awardRetroAchievement({
    required int achievementId,
    required String title,
    String description = '',
    String gameTitle = '',
    required int points,
    required bool hardcore,
  }) async {
    if (achievementId > 0 && unlockedRaIds.contains(achievementId)) {
      return 0;
    }
    if (achievementId > 0) {
      unlockedRaIds.add(achievementId);
    }
    unlockedAchievements.insert(
      0,
      UnlockedAchievementRecord(
        id: achievementId,
        title: title,
        description: description,
        points: points,
        hardcore: hardcore,
        gameTitle: gameTitle,
        unlockedAt: DateTime.now(),
      ),
    );
    final base = points <= 0 ? 10 : points * 10;
    final xp = hardcore ? (base * 3) ~/ 2 : base;
    _addXp(
      xp,
      'Conquista: $title (${points}pts${hardcore ? ' Hardcore' : ''})',
      'achievement',
    );
    final info = NativeBridge.instance.raUserInfo();
    if (info != null) {
      _applyRaUser(info);
    }
    await save();
    notifyListeners();
    return xp;
  }

  Future<void> checkLibraryMilestones({
    required int realGamesCount,
    required int uniqueSystemsCount,
    required int totalPlaySeconds,
  }) async {
    var changed = false;
    if (realGamesCount >= 1) {
      changed |= _grantMilestone('first_rom', 'Colecionador Iniciante', 50);
    }
    if (uniqueSystemsCount >= 3) {
      changed |= _grantMilestone('multi_console_3', 'Explorador Retrô (3+ consoles)', 100);
    }
    if (totalPlaySeconds >= 600) {
      changed |= _grantMilestone('play_10m', 'Aquecendo os Controles (10min)', 75);
    }
    if (totalPlaySeconds >= 3600) {
      changed |= _grantMilestone('play_1h', 'Maratonista (1h jogada)', 200);
    }
    if (changed) {
      await save();
      notifyListeners();
    }
  }

  bool _grantMilestone(String id, String title, int xp) {
    if (unlockedMilestones.contains(id)) return false;
    unlockedMilestones.add(id);
    _addXp(xp, 'Marco: $title', 'milestone');
    return true;
  }

  void _addXp(int xp, String title, String kind) {
    totalXp += xp;
    recentLog.insert(
      0,
      XpLogEntry(
        title: title,
        xp: xp,
        kind: kind,
        timestamp: DateTime.now(),
      ),
    );
    if (recentLog.length > 30) {
      recentLog.removeRange(30, recentLog.length);
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'displayName': displayName,
        'bio': bio,
        'favoriteSystem': favoriteSystem,
        'avatarPath': avatarPath,
        'totalXp': totalXp,
        'pendingPlaySeconds': pendingPlaySeconds,
        'raUsername': raUsername,
        'raAvatarUrl': raAvatarUrl,
        'raScore': raScore,
        'raScoreCasual': raScoreCasual,
        'raHardcore': raHardcore,
        'unlockedRaIds': unlockedRaIds.toList(),
        'unlockedMilestones': unlockedMilestones.toList(),
        'recentLog': recentLog.map((e) => e.toJson()).toList(),
        'unlockedAchievements':
            unlockedAchievements.map((e) => e.toJson()).toList(),
      };

  Future<void> save() async {
    final token = raToken;
    if (token != null && token.isNotEmpty) {
      await _credentialStore.write(username: raUsername, token: token);
    } else {
      await _credentialStore.clear();
    }
    await _saveProfileJson(jsonEncode(toJson()));
  }
}
