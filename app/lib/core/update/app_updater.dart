import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../cloud/cloud_sync_manifest.dart';

/// Represents a downloadable asset attached to a GitHub release.
class ReleaseAsset {
  final String name;
  final String downloadUrl;
  final int size;
  final String? digest;

  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.size,
    this.digest,
  });

  factory ReleaseAsset.fromJson(Map<String, dynamic> json) {
    return ReleaseAsset(
      name: (json['name'] as String?)?.trim() ?? '',
      downloadUrl: (json['browser_download_url'] as String?)?.trim() ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      digest: (json['digest'] as String?)?.trim(),
    );
  }
}

/// Parsed metadata for a GitHub release.
class AppReleaseInfo {
  final String tagName;
  final String version;
  final String name;
  final String changelog;
  final String htmlUrl;
  final DateTime? publishedAt;
  final bool isPrerelease;
  final List<ReleaseAsset> assets;
  final ReleaseAsset? matchedAsset;
  final String? expectedSha256;

  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.name,
    required this.changelog,
    required this.htmlUrl,
    this.publishedAt,
    this.isPrerelease = false,
    this.assets = const <ReleaseAsset>[],
    this.matchedAsset,
    this.expectedSha256,
  });

  /// Best URL to open or download for the current platform.
  String get bestActionUrl =>
      (matchedAsset != null && matchedAsset!.downloadUrl.isNotEmpty)
          ? matchedAsset!.downloadUrl
          : htmlUrl;
}

enum UpdateCheckStatus {
  updateAvailable,
  upToDate,
  noReleases,
  error,
}

/// Result returned by [AppUpdater.checkForUpdates].
class UpdateCheckResult {
  final UpdateCheckStatus status;
  final String currentVersion;
  final AppReleaseInfo? latestRelease;
  final bool fromCache;
  final int? statusCode;
  final String? errorMessage;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.latestRelease,
    this.fromCache = false,
    this.statusCode,
    this.errorMessage,
  });

  bool get updateAvailable => status == UpdateCheckStatus.updateAvailable;
}

/// HTTP response abstraction for injectable testing.
class UpdaterHttpResponse {
  final int statusCode;
  final String body;

  const UpdaterHttpResponse({
    required this.statusCode,
    required this.body,
  });
}

typedef UpdaterHttpFetcher = Future<UpdaterHttpResponse> Function(
  Uri uri,
  Map<String, String> headers,
  Duration timeout,
);

/// Queries GitHub Releases for `wanderssonalves/universal-emu`, caches results
/// for 12 hours, compares versions via SemVer, matches platform-specific
/// installers/APKs, extracts changelogs, and verifies SHA-256 integrity.
class AppUpdater {
  static const String releasesApiUrl =
      'https://api.github.com/repos/wanderssonalves/universal-emu/releases';
  static const String releasesWebUrl =
      'https://github.com/wanderssonalves/universal-emu/releases';
  static const Duration cacheTtl = Duration(hours: 12);
  static const Duration requestTimeout = Duration(seconds: 6);

  static final AppUpdater instance = AppUpdater();

  final UpdaterHttpFetcher _httpGet;
  final DateTime Function() _now;
  final Duration _cacheTtl;
  final Duration _timeout;

  DateTime? _cachedAt;
  String? _cachedRawBody;
  int? _cachedStatusCode;

  AppUpdater({
    UpdaterHttpFetcher? httpGet,
    DateTime Function()? now,
    Duration cacheTtl = AppUpdater.cacheTtl,
    Duration timeout = AppUpdater.requestTimeout,
  })  : _httpGet = httpGet ?? _defaultHttpGet,
        _now = now ?? DateTime.now,
        _cacheTtl = cacheTtl,
        _timeout = timeout;

  /// Clears the in-memory 12h release cache.
  void clearCache() {
    _cachedAt = null;
    _cachedRawBody = null;
    _cachedStatusCode = null;
  }

  /// Whether a valid, non-expired cache entry currently exists.
  bool get hasValidCache {
    final ts = _cachedAt;
    if (ts == null || _cachedRawBody == null) return false;
    return _now().difference(ts) < _cacheTtl;
  }

  /// Compares two SemVer 2.0.0 version strings (ignoring leading `v`/`V` and
  /// `+build` metadata).
  ///
  /// Returns:
  /// - `> 0` if [a] is newer than [b]
  /// - `< 0` if [a] is older than [b]
  /// - `0` if [a] and [b] are equivalent
  static int compareSemVer(String a, String b) {
    final pa = _ParsedSemVer.parse(a);
    final pb = _ParsedSemVer.parse(b);

    if (pa.major != pb.major) return pa.major.compareTo(pb.major);
    if (pa.minor != pb.minor) return pa.minor.compareTo(pb.minor);
    if (pa.patch != pb.patch) return pa.patch.compareTo(pb.patch);

    if (pa.preRelease.isEmpty && pb.preRelease.isEmpty) return 0;
    if (pa.preRelease.isEmpty) return 1; // stable > prerelease
    if (pb.preRelease.isEmpty) return -1; // prerelease < stable

    final len = pa.preRelease.length < pb.preRelease.length
        ? pa.preRelease.length
        : pb.preRelease.length;
    for (var i = 0; i < len; i++) {
      final ia = pa.preRelease[i];
      final ib = pb.preRelease[i];
      if (ia == ib) continue;
      final na = int.tryParse(ia);
      final nb = int.tryParse(ib);
      if (na != null && nb != null) {
        return na.compareTo(nb);
      }
      if (na != null) return -1; // numeric < alphanumeric per SemVer 2.0.0
      if (nb != null) return 1;
      return ia.compareTo(ib);
    }
    return pa.preRelease.length.compareTo(pb.preRelease.length);
  }

  /// Returns `true` when [latest] is strictly newer than [current].
  static bool isNewerVersion(String latest, String current) =>
      compareSemVer(latest, current) > 0;

  /// Selects the best matching release asset for Windows x64 or Android arm64.
  static ReleaseAsset? matchPlatformAsset(
    List<ReleaseAsset> assets, {
    required bool isAndroid,
    required bool isWindows,
  }) {
    final candidates = assets.where((a) {
      final lower = a.name.toLowerCase();
      if (lower.isEmpty || a.downloadUrl.isEmpty) return false;
      if (lower.endsWith('.sha256') ||
          lower.endsWith('.sha256sum') ||
          lower.endsWith('.sig') ||
          lower.endsWith('.asc') ||
          lower.endsWith('.txt') ||
          lower.contains('sha256') ||
          lower.contains('checksum')) {
        return false;
      }
      return true;
    }).toList();

    if (candidates.isEmpty) return null;

    if (isAndroid) {
      final apks = candidates
          .where((a) => a.name.toLowerCase().endsWith('.apk'))
          .toList();
      if (apks.isEmpty) return null;
      for (final a in apks) {
        final lower = a.name.toLowerCase();
        if (lower.contains('arm64') || lower.contains('aarch64')) {
          return a;
        }
      }
      for (final a in apks) {
        if (a.name.toLowerCase().contains('android')) return a;
      }
      return apks.first;
    }

    if (isWindows) {
      final winAssets = candidates.where((a) {
        final lower = a.name.toLowerCase();
        return lower.endsWith('.exe') ||
            lower.endsWith('.msix') ||
            lower.endsWith('.msi') ||
            lower.endsWith('.zip');
      }).toList();
      if (winAssets.isEmpty) return null;
      // Prefer Windows x64 installer (.exe/.msix/.msi) over portable .zip when both exist.
      for (final a in winAssets) {
        final lower = a.name.toLowerCase();
        final isWin = lower.contains('win') || lower.contains('windows');
        final isX64 = lower.contains('x64') ||
            lower.contains('amd64') ||
            lower.contains('x86_64') ||
            lower.contains('win64');
        final isInstaller = lower.endsWith('.exe') ||
            lower.endsWith('.msix') ||
            lower.endsWith('.msi');
        if (isWin && isX64 && isInstaller) return a;
      }
      for (final a in winAssets) {
        final lower = a.name.toLowerCase();
        final isWin = lower.contains('win') || lower.contains('windows');
        final isX64 = lower.contains('x64') ||
            lower.contains('amd64') ||
            lower.contains('x86_64') ||
            lower.contains('win64');
        if (isWin && isX64) return a;
      }
      for (final a in winAssets) {
        final lower = a.name.toLowerCase();
        if (lower.contains('win') || lower.contains('windows')) return a;
      }
      for (final a in winAssets) {
        final lower = a.name.toLowerCase();
        if (lower.endsWith('.exe') || lower.endsWith('.msix')) return a;
      }
      return winAssets.first;
    }

    return candidates.first;
  }

  /// Extracts a clean, user-readable changelog summary from a GitHub release
  /// Markdown `body`.
  static String extractChangelog(String? rawBody) {
    if (rawBody == null || rawBody.trim().isEmpty) return '';
    final lines = rawBody.replaceAll('\r\n', '\n').split('\n');
    final cleaned = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        if (cleaned.isNotEmpty && cleaned.last.isNotEmpty) {
          cleaned.add('');
        }
        continue;
      }
      // Strip leading markdown heading markers for compact display.
      final withoutHeading = trimmed.replaceFirst(RegExp(r'^#{1,6}\s+'), '');
      cleaned.add(withoutHeading);
    }
    while (cleaned.isNotEmpty && cleaned.last.isEmpty) {
      cleaned.removeLast();
    }
    return cleaned.join('\n');
  }

  /// Extracts a 64-char SHA-256 hex digest from either the matched asset's
  /// GitHub `digest` field (`sha256:<hex>`) or the release notes body.
  static String? extractExpectedSha256({
    ReleaseAsset? asset,
    String? releaseBody,
  }) {
    final digest = asset?.digest?.trim() ?? '';
    final digestMatch = RegExp(
      r'^(?:sha256:)?([0-9a-fA-F]{64})$',
    ).firstMatch(digest);
    if (digestMatch != null) {
      return digestMatch.group(1)!.toLowerCase();
    }

    if (releaseBody == null || releaseBody.isEmpty) return null;
    if (asset != null && asset.name.isNotEmpty) {
      final escapedName = RegExp.escape(asset.name);
      final assetLineRegex = RegExp(
        '([0-9a-fA-F]{64})\\s+\\*?$escapedName',
        caseSensitive: false,
      );
      final m1 = assetLineRegex.firstMatch(releaseBody);
      if (m1 != null) return m1.group(1)!.toLowerCase();

      final reverseRegex = RegExp(
        '$escapedName[^0-9a-fA-F]*([0-9a-fA-F]{64})',
        caseSensitive: false,
      );
      final m2 = reverseRegex.firstMatch(releaseBody);
      if (m2 != null) return m2.group(1)!.toLowerCase();
    }

    final generic = RegExp(
      r'sha256\s*[:=]\s*([0-9a-fA-F]{64})',
      caseSensitive: false,
    ).firstMatch(releaseBody);
    return generic?.group(1)?.toLowerCase();
  }

  /// Verifies that [bytes] match [expectedHex] using FIPS 180-4 SHA-256.
  static bool verifySha256(List<int> bytes, String expectedHex) {
    final normalized = expectedHex
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'^sha256:'), '');
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(normalized)) {
      return false;
    }
    return sha256Hex(bytes) == normalized;
  }

  /// Verifies a file on disk against [expectedHex] using SHA-256.
  static Future<bool> verifyFileSha256(
    String filePath,
    String expectedHex,
  ) async {
    final file = File(filePath);
    if (!file.existsSync()) return false;
    final bytes = await file.readAsBytes();
    return verifySha256(bytes, expectedHex);
  }

  /// Checks GitHub Releases for a newer version than [currentVersion].
  ///
  /// Uses the 12-hour cache unless [forceRefresh] is `true`.
  Future<UpdateCheckResult> checkForUpdates({
    required String currentVersion,
    bool? isAndroid,
    bool? isWindows,
    bool includePrereleases = false,
    bool forceRefresh = false,
  }) async {
    final android = isAndroid ?? (!kIsWeb && Platform.isAndroid);
    final windows = isWindows ?? (!kIsWeb && Platform.isWindows);

    String rawBody;
    int statusCode;
    var fromCache = false;

    if (!forceRefresh && hasValidCache) {
      rawBody = _cachedRawBody!;
      statusCode = _cachedStatusCode ?? 200;
      fromCache = true;
    } else {
      try {
        final response = await _httpGet(
          Uri.parse(releasesApiUrl),
          <String, String>{
            HttpHeaders.userAgentHeader: 'UniversalEmu/$currentVersion',
            HttpHeaders.acceptHeader: 'application/vnd.github+json',
          },
          _timeout,
        ).timeout(_timeout);
        statusCode = response.statusCode;
        rawBody = response.body;
        if (statusCode == 200) {
          _cachedAt = _now();
          _cachedRawBody = rawBody;
          _cachedStatusCode = statusCode;
        }
      } on TimeoutException {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          errorMessage: 'Timeout ao consultar atualizações.',
        );
      } catch (e) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          errorMessage: e.toString(),
        );
      }
    }

    if (statusCode == 404) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.noReleases,
        currentVersion: currentVersion,
        fromCache: fromCache,
        statusCode: statusCode,
      );
    }
    if (statusCode != 200) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        fromCache: fromCache,
        statusCode: statusCode,
        errorMessage: 'HTTP $statusCode',
      );
    }

    try {
      final decoded = jsonDecode(rawBody);
      final rawList = decoded is List
          ? decoded
          : (decoded is Map<String, dynamic> ? <dynamic>[decoded] : <dynamic>[]);

      final releases = <AppReleaseInfo>[];
      for (final item in rawList) {
        if (item is! Map<String, dynamic>) continue;
        if (item['draft'] == true) continue;
        final prerelease = item['prerelease'] == true;
        if (prerelease && !includePrereleases) continue;

        final tag = (item['tag_name'] as String?)?.trim() ?? '';
        if (tag.isEmpty) continue;

        final rawAssets = (item['assets'] as List<dynamic>?) ?? const <dynamic>[];
        final assets = rawAssets
            .whereType<Map<String, dynamic>>()
            .map(ReleaseAsset.fromJson)
            .toList();
        final matchedAsset = matchPlatformAsset(
          assets,
          isAndroid: android,
          isWindows: windows,
        );
        final body = item['body'] as String?;
        final publishedStr = item['published_at'] as String?;
        final releaseName = (item['name'] as String?)?.trim().isNotEmpty == true
            ? (item['name'] as String).trim()
            : tag;
        // For rolling `latest` releases, extract SemVer from release notes/title if present.
        var resolvedVersion = tag.replaceFirst(RegExp(r'^[vV]'), '');
        if (!RegExp(r'^\d+\.\d+').hasMatch(resolvedVersion)) {
          final fromMeta = RegExp(r'\bv?(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)\b')
              .firstMatch('$releaseName\n${body ?? ''}');
          if (fromMeta != null) {
            resolvedVersion = fromMeta.group(1)!;
          }
        }

        releases.add(
          AppReleaseInfo(
            tagName: tag,
            version: resolvedVersion,
            name: releaseName,
            changelog: extractChangelog(body),
            htmlUrl: (item['html_url'] as String?)?.trim().isNotEmpty == true
                ? (item['html_url'] as String).trim()
                : releasesWebUrl,
            publishedAt:
                publishedStr != null ? DateTime.tryParse(publishedStr) : null,
            isPrerelease: prerelease,
            assets: assets,
            matchedAsset: matchedAsset,
            expectedSha256: extractExpectedSha256(
              asset: matchedAsset,
              releaseBody: body,
            ),
          ),
        );
      }

      if (releases.isEmpty) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.noReleases,
          currentVersion: currentVersion,
          fromCache: fromCache,
          statusCode: statusCode,
        );
      }

      // Pick the highest SemVer release (preferring releases with a platform asset on tie).
      releases.sort((a, b) {
        final cmp = compareSemVer(b.version, a.version);
        if (cmp != 0) return cmp;
        final aHas = a.matchedAsset != null ? 1 : 0;
        final bHas = b.matchedAsset != null ? 1 : 0;
        return bHas.compareTo(aHas);
      });

      final latest = releases.first;
      final newer = isNewerVersion(latest.version, currentVersion);
      return UpdateCheckResult(
        status: newer
            ? UpdateCheckStatus.updateAvailable
            : UpdateCheckStatus.upToDate,
        currentVersion: currentVersion,
        latestRelease: latest,
        fromCache: fromCache,
        statusCode: statusCode,
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        fromCache: fromCache,
        statusCode: statusCode,
        errorMessage: e.toString(),
      );
    }
  }

  static Future<UpdaterHttpResponse> _defaultHttpGet(
    Uri uri,
    Map<String, String> headers,
    Duration timeout,
  ) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(uri).timeout(timeout);
      headers.forEach((key, value) => req.headers.set(key, value));
      final res = await req.close().timeout(timeout);
      final body = await res.transform(utf8.decoder).join().timeout(timeout);
      return UpdaterHttpResponse(statusCode: res.statusCode, body: body);
    } finally {
      client.close(force: true);
    }
  }
}

class _ParsedSemVer {
  final int major;
  final int minor;
  final int patch;
  final List<String> preRelease;

  const _ParsedSemVer({
    required this.major,
    required this.minor,
    required this.patch,
    required this.preRelease,
  });

  factory _ParsedSemVer.parse(String raw) {
    var clean = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    // Ignore build metadata (+...)
    final plusIdx = clean.indexOf('+');
    if (plusIdx >= 0) {
      clean = clean.substring(0, plusIdx);
    }
    var pre = <String>[];
    final dashIdx = clean.indexOf('-');
    if (dashIdx >= 0) {
      final preStr = clean.substring(dashIdx + 1).trim();
      clean = clean.substring(0, dashIdx);
      if (preStr.isNotEmpty) {
        pre = preStr.split('.').where((s) => s.isNotEmpty).toList();
      }
    }
    final parts = clean.split('.');
    int partAt(int i) =>
        i < parts.length ? (int.tryParse(parts[i].trim()) ?? 0) : 0;

    return _ParsedSemVer(
      major: partAt(0),
      minor: partAt(1),
      patch: partAt(2),
      preRelease: pre,
    );
  }
}
