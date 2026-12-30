import 'dart:io';
import 'dart:typed_data';

import 'cloud_sync_manifest.dart';

/// Represents a local eligible save file discovered inside `<savesDir>`.
class LocalSaveCandidate {
  final File file;
  /// Relative path inside the bucket using `/` separators (e.g. `mario.srm` or
  /// `sdmc/Nintendo 3DS/.../title/00040000/00055e00/data/00000001/main`).
  final String subPath;
  /// Encoded single-segment remote filename stored inside
  /// `UniversalEmu/Saves/<bucket>/` on Google Drive.
  final String remoteName;
  final Uint8List bytes;
  final String sha256;
  final DateTime modifiedUtc;

  const LocalSaveCandidate({
    required this.file,
    required this.subPath,
    required this.remoteName,
    required this.bytes,
    required this.sha256,
    required this.modifiedUtc,
  });
}

/// Discovers real battery saves, save states, and nested 3D console saves
/// (Citra 3DS `sdmc/`, PPSSPP `SAVEDATA/`, Dolphin `GC/` & `Wii/title/`,
/// PCSX2 `memcards/`, Play! `Play Data Files/`) while strictly excluding
/// shader caches, firmware/NAND system files, logs, and temporary backups.
class CloudSaveScanner {
  CloudSaveScanner._();

  static const String nestedSlashToken = '__ue_slash__';

  static const Set<String> batterySaveExtensions = <String>{
    '.srm',
    '.sav',
    '.mcr',
    '.eep',
    '.fla',
    '.dsv',
    '.rtc',
    '.nv',
    '.ram',
    '.brm',
    '.mcd',
    '.ps2',
    '.gci',
    '.raw',
    '.vms',
    '.vmu',
    '.nvram',
    '.flash',
  };

  static final RegExp _saveStateExtPattern = RegExp(r'^\.(state[0-9]?|ppst)$');

  static const Set<String> _excludedExtensions = <String>{
    '.bak',
    '.tmp',
    '.sync_tmp',
    '.log',
    '.cache',
    '.uidcache',
    '.prx',
    '.pgf',
    '.bwfon',
    '.dic',
    '.cer',
  };

  /// Normalizes Drive folder bucket names across case-insensitive (Windows)
  /// and case-sensitive (Android/Linux) filesystems so PC and Mobile share the
  /// exact same canonical Google Drive folder (`UniversalEmu/Saves/Citra`, etc.).
  static String canonicalRemoteBucket(String bucket) {
    switch (bucket.trim().toLowerCase()) {
      case 'citra':
        return 'Citra';
      case 'psp':
        return 'PSP';
      case 'ppsspp':
        return 'PPSSPP';
      case 'user':
        return 'User';
      case 'mupen64plus':
        return 'Mupen64plus';
      case 'play data files':
        return 'Play Data Files';
      default:
        return bucket.trim();
    }
  }

  /// Maps a Libretro `coreId` to additional directory names that the core
  /// actually creates inside `savesDir` (e.g. `citra` -> `Citra`,
  /// `ppsspp` -> `PSP`, `dolphin` -> `User` / `dolphin-emu`).
  static List<String> extraBucketsForCore(String coreId) {
    switch (coreId.trim().toLowerCase()) {
      case 'citra':
      case 'azahar':
        return const <String>['Citra'];
      case 'ppsspp':
        return const <String>['PSP', 'PPSSPP'];
      case 'dolphin':
        return const <String>['User', 'dolphin-emu'];
      case 'mupen64plus_next':
      case 'mupen64plus':
        return const <String>['Mupen64plus'];
      case 'pcsx2':
      case 'lrps2':
      case 'play':
        return const <String>['pcsx2', 'Play Data Files'];
      default:
        return const <String>[];
    }
  }

  /// Encodes a POSIX relative subpath (`a/b/c`) into a flat remote filename
  /// safe for a single Google Drive folder without 18+ nested folder RPCs.
  static String encodeRemoteName(String subPath) {
    final normalized = subPath.replaceAll('\\', '/');
    if (!normalized.contains('/')) return normalized;
    return normalized.replaceAll('/', nestedSlashToken);
  }

  /// Decodes a Google Drive filename back into a safe POSIX relative subpath.
  /// Returns `null` if the decoded path is empty or attempts path traversal.
  static String? decodeRemoteName(String remoteName) {
    final trimmed = remoteName.trim();
    if (trimmed.isEmpty) return null;
    final decoded = trimmed.contains(nestedSlashToken)
        ? trimmed.replaceAll(nestedSlashToken, '/')
        : trimmed;
    if (decoded.startsWith('/') || decoded.startsWith('\\')) return null;
    final segments = decoded.split('/');
    for (final seg in segments) {
      if (seg.isEmpty || seg == '.' || seg == '..' || seg.contains('\\')) {
        return null;
      }
    }
    return decoded;
  }

  /// Truncates a device hostname safely so `'ue_device'` + value never exceeds
  /// Google Drive's strict 124-byte `appProperties` limit.
  static String safeDeviceProperty(String rawDeviceName) {
    final trimmed = rawDeviceName.trim();
    if (trimmed.isEmpty) return 'UniversalEmu';
    if (trimmed.length <= 48) return trimmed;
    return trimmed.substring(0, 48);
  }

  /// Determines whether a file at [subPath] (relative to [bucket]) with
  /// [sizeBytes] is an eligible user save or save state.
  static bool isEligibleSave({
    required String bucket,
    required String subPath,
    required int sizeBytes,
    required bool includeSaveStates,
    required int maxSaveStateBytes,
    bool allowZeroSizeMetadata = false,
  }) {
    if (allowZeroSizeMetadata ? sizeBytes < 0 : sizeBytes <= 0) return false;
    if (sizeBytes > maxSaveStateBytes) return false;

    final norm = subPath.replaceAll('\\', '/');
    final parts = norm.split('/');
    if (parts.isEmpty) return false;
    for (final p in parts) {
      if (p.isEmpty || p == '.' || p == '..' || p.startsWith('.')) {
        return false;
      }
    }

    final fileName = parts.last;
    final lowerName = fileName.toLowerCase();
    if (lowerName.contains('.conflict_') || lowerName.endsWith('.sync_tmp')) {
      return false;
    }

    final dot = lowerName.lastIndexOf('.');
    final ext = dot >= 0 ? lowerName.substring(dot) : '';
    if (_excludedExtensions.contains(ext)) {
      return false;
    }

    final bucketLower = bucket.toLowerCase();
    final normLower = norm.toLowerCase();

    // Never upload known cache / shader / firmware / config / cheats subtrees.
    if (bucketLower == 'cheats') return false;
    if (normLower.startsWith('shaders/') ||
        normLower.contains('/shaders/') ||
        normLower.startsWith('cache/') ||
        normLower.contains('/cache/') ||
        normLower.startsWith('logs/') ||
        normLower.contains('/logs/') ||
        normLower.startsWith('config/') ||
        normLower.contains('/config/') ||
        normLower.startsWith('cheats/') ||
        normLower.contains('/cheats/') ||
        normLower.startsWith('sysdata/') ||
        normLower.contains('/sysdata/') ||
        normLower.startsWith('nand/flash') ||
        normLower.startsWith('nand/ipl') ||
        normLower.startsWith('system/') ||
        normLower.startsWith('wii/shared2/')) {
      return false;
    }

    // 1. Standard battery save extensions (top-level or nested).
    if (ext.isNotEmpty && batterySaveExtensions.contains(ext)) {
      return true;
    }

    // 2. Save state extensions when enabled.
    if (ext.isNotEmpty && _saveStateExtPattern.hasMatch(ext)) {
      return includeSaveStates;
    }

    // 3. Console-specific nested save directories (e.g. 3DS extensionless `main`).
    if (bucketLower == 'citra' || bucketLower == 'azahar') {
      if (normLower.startsWith('sdmc/')) return true;
      if (normLower.startsWith('nand/data/') &&
          normLower.contains('/extdata/')) {
        return true;
      }
      return false;
    }

    if (bucketLower == 'psp' || bucketLower == 'ppsspp') {
      if (normLower.startsWith('savedata/') ||
          normLower.contains('/savedata/')) {
        return true;
      }
      return false;
    }

    if (bucketLower == 'user' ||
        bucketLower == 'dolphin-emu' ||
        bucketLower == 'dolphin') {
      if (normLower.startsWith('gc/') ||
          normLower.contains('/gc/') ||
          normLower.startsWith('wii/title/') ||
          normLower.contains('/wii/title/')) {
        return true;
      }
      if (includeSaveStates &&
          (normLower.startsWith('statesaves/') ||
              normLower.contains('/statesaves/'))) {
        return true;
      }
      return false;
    }

    if (bucketLower == 'pcsx2' ||
        bucketLower == 'play data files' ||
        bucketLower == 'play') {
      if (normLower.startsWith('memcards/') ||
          normLower.startsWith('arcadesaves/') ||
          normLower.startsWith('vms/') ||
          normLower.startsWith('saves/')) {
        return true;
      }
      return false;
    }

    return false;
  }

  /// Scans [bucketDir] for all eligible save files.
  /// - When [isRootBucket] is `true`, only direct files inside `savesDir` are
  ///   scanned (subdirectories are separate buckets).
  /// - Otherwise scans recursively (skipping excluded cache/NAND subtrees).
  static Future<Map<String, LocalSaveCandidate>> scanBucket({
    required Directory bucketDir,
    required String bucket,
    required bool isRootBucket,
    required bool includeSaveStates,
    required int maxSaveStateBytes,
  }) async {
    final result = <String, LocalSaveCandidate>{};
    if (!bucketDir.existsSync()) return result;
    if (bucket.toLowerCase() == 'cheats') return result;

    final rootPath =
        bucketDir.path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');

    await for (final entity in bucketDir.list(
      recursive: !isRootBucket,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final fullNorm = entity.path.replaceAll('\\', '/');
      if (!fullNorm.startsWith('$rootPath/')) continue;
      final subPath = fullNorm.substring(rootPath.length + 1);
      final stat = await entity.stat();
      if (!isEligibleSave(
        bucket: bucket,
        subPath: subPath,
        sizeBytes: stat.size,
        includeSaveStates: includeSaveStates,
        maxSaveStateBytes: maxSaveStateBytes,
      )) {
        continue;
      }
      final bytes = await entity.readAsBytes();
      if (bytes.isEmpty) continue;
      final remoteName = encodeRemoteName(subPath);
      result[subPath] = LocalSaveCandidate(
        file: entity,
        subPath: subPath,
        remoteName: remoteName,
        bytes: bytes,
        sha256: sha256Hex(bytes),
        modifiedUtc: stat.modified.toUtc(),
      );
    }
    return result;
  }
}
