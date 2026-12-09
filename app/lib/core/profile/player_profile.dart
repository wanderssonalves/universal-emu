import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../bridge/native_bridge.dart';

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
  PlayerProfileStore._();
  static final PlayerProfileStore instance = PlayerProfileStore._();

  String displayName = 'Wandersson';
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
    try {
      final raw = await NativeBridge.instance.loadProfileJson();
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        displayName = (m['displayName'] as String?) ?? 'Wandersson';
        bio = (m['bio'] as String?) ?? 'Colecionador Retrô';
        favoriteSystem = (m['favoriteSystem'] as String?) ?? 'Game Boy Advance';
        avatarPath = m['avatarPath'] as String?;
        totalXp = (m['totalXp'] as int?) ?? 0;
        pendingPlaySeconds = (m['pendingPlaySeconds'] as int?) ?? 0;
        raUsername = m['raUsername'] as String?;
        raToken = m['raToken'] as String?;
        raAvatarUrl = m['raAvatarUrl'] as String?;
        raScore = (m['raScore'] as int?) ?? 0;
        raScoreCasual = (m['raScoreCasual'] as int?) ?? 0;
        raHardcore = (m['raHardcore'] as bool?) ?? true;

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

    NativeBridge.instance.raSetHardcore(raHardcore);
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

    final res = await NativeBridge.instance.raLoginToken(raUsername!, raToken!);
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
    NativeBridge.instance.raLogout();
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
    if (displayName == 'Wandersson' &&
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
    NativeBridge.instance.raSetHardcore(enabled);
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

  Future<void> save() async {
    final data = <String, dynamic>{
      'displayName': displayName,
      'bio': bio,
      'favoriteSystem': favoriteSystem,
      'avatarPath': avatarPath,
      'totalXp': totalXp,
      'pendingPlaySeconds': pendingPlaySeconds,
      'raUsername': raUsername,
      'raToken': raToken,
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
    await NativeBridge.instance.saveProfileJson(jsonEncode(data));
  }
}
