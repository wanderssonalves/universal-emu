import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Pure-Dart SHA-256 implementation (FIPS 180-4) with zero external packages.
class _Sha256Engine {
  static final Uint32List _initHash = _computeInitHash();
  static final Uint32List _roundConsts = _computeRoundConsts();

  static List<int> _firstPrimes(int count) {
    final primes = <int>[];
    var candidate = 2;
    while (primes.length < count) {
      var isPrime = true;
      for (final p in primes) {
        if (p * p > candidate) break;
        if (candidate % p == 0) {
          isPrime = false;
          break;
        }
      }
      if (isPrime) primes.add(candidate);
      candidate++;
    }
    return primes;
  }

  static Uint32List _computeInitHash() {
    final primes = _firstPrimes(8);
    final out = Uint32List(8);
    for (var i = 0; i < 8; i++) {
      final root = math.sqrt(primes[i]);
      final frac = root - root.floorToDouble();
      out[i] = (frac * 4294967296.0).floor() & 0xffffffff;
    }
    return out;
  }

  static Uint32List _computeRoundConsts() {
    final primes = _firstPrimes(64);
    final out = Uint32List(64);
    for (var i = 0; i < 64; i++) {
      final root = math.pow(primes[i], 1.0 / 3.0).toDouble();
      final frac = root - root.floorToDouble();
      out[i] = (frac * 4294967296.0).floor() & 0xffffffff;
    }
    return out;
  }

  static int _rotr(int x, int n) =>
      ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

  static Uint8List digest(List<int> input) {
    final msgLen = input.length;
    final bitLen = msgLen * 8;
    final padZeroCount = (55 - (msgLen % 64) + 64) % 64;
    final totalLen = msgLen + 1 + padZeroCount + 8;

    final padded = Uint8List(totalLen);
    padded.setRange(0, msgLen, input);
    padded[msgLen] = 0x80;

    final lenView = ByteData.sublistView(padded, totalLen - 8, totalLen);
    lenView.setUint32(0, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.big);
    lenView.setUint32(4, bitLen & 0xffffffff, Endian.big);

    var h0 = _initHash[0];
    var h1 = _initHash[1];
    var h2 = _initHash[2];
    var h3 = _initHash[3];
    var h4 = _initHash[4];
    var h5 = _initHash[5];
    var h6 = _initHash[6];
    var h7 = _initHash[7];

    final w = Uint32List(64);
    final data = ByteData.sublistView(padded);

    for (var offset = 0; offset < totalLen; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = data.getUint32(offset + i * 4, Endian.big);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h0;
      var b = h1;
      var c = h2;
      var d = h3;
      var e = h4;
      var f = h5;
      var g = h6;
      var h = h7;

      for (var i = 0; i < 64; i++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + _roundConsts[i] + w[i]) & 0xffffffff;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    final out = Uint8List(32);
    final outView = ByteData.sublistView(out);
    outView.setUint32(0, h0, Endian.big);
    outView.setUint32(4, h1, Endian.big);
    outView.setUint32(8, h2, Endian.big);
    outView.setUint32(12, h3, Endian.big);
    outView.setUint32(16, h4, Endian.big);
    outView.setUint32(20, h5, Endian.big);
    outView.setUint32(24, h6, Endian.big);
    outView.setUint32(28, h7, Endian.big);
    return out;
  }
}

/// Computes the raw 32-byte SHA-256 digest of [bytes].
Uint8List sha256Bytes(List<int> bytes) => _Sha256Engine.digest(bytes);

/// Computes the lowercase hexadecimal SHA-256 digest of [bytes].
String sha256Hex(List<int> bytes) {
  final digest = _Sha256Engine.digest(bytes);
  final buf = StringBuffer();
  for (final b in digest) {
    buf.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}

/// Per-file synchronization state tracked inside [CloudSyncManifest].
class CloudSyncManifestEntry {
  final String relativePath;
  final String sha256;
  final int sizeBytes;
  final DateTime localModifiedUtc;
  final String? remoteFileId;
  final DateTime? remoteModifiedUtc;
  final String? lastSyncedSha256;

  const CloudSyncManifestEntry({
    required this.relativePath,
    required this.sha256,
    required this.sizeBytes,
    required this.localModifiedUtc,
    this.remoteFileId,
    this.remoteModifiedUtc,
    this.lastSyncedSha256,
  });

  CloudSyncManifestEntry copyWith({
    String? relativePath,
    String? sha256,
    int? sizeBytes,
    DateTime? localModifiedUtc,
    String? remoteFileId,
    DateTime? remoteModifiedUtc,
    String? lastSyncedSha256,
  }) {
    return CloudSyncManifestEntry(
      relativePath: relativePath ?? this.relativePath,
      sha256: sha256 ?? this.sha256,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      localModifiedUtc: localModifiedUtc ?? this.localModifiedUtc,
      remoteFileId: remoteFileId ?? this.remoteFileId,
      remoteModifiedUtc: remoteModifiedUtc ?? this.remoteModifiedUtc,
      lastSyncedSha256: lastSyncedSha256 ?? this.lastSyncedSha256,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'relativePath': relativePath,
        'sha256': sha256,
        'sizeBytes': sizeBytes,
        'localModifiedUtc': localModifiedUtc.toUtc().toIso8601String(),
        if (remoteFileId != null) 'remoteFileId': remoteFileId,
        if (remoteModifiedUtc != null)
          'remoteModifiedUtc': remoteModifiedUtc!.toUtc().toIso8601String(),
        if (lastSyncedSha256 != null) 'lastSyncedSha256': lastSyncedSha256,
      };

  static CloudSyncManifestEntry? fromJson(Map<String, dynamic> json) {
    final relativePath = json['relativePath'] as String?;
    final sha = json['sha256'] as String?;
    final size = (json['sizeBytes'] as num?)?.toInt();
    final localModStr = json['localModifiedUtc'] as String?;
    if (relativePath == null ||
        relativePath.isEmpty ||
        sha == null ||
        size == null ||
        localModStr == null) {
      return null;
    }
    final localMod = DateTime.tryParse(localModStr)?.toUtc();
    if (localMod == null) return null;
    final remoteModStr = json['remoteModifiedUtc'] as String?;
    return CloudSyncManifestEntry(
      relativePath: relativePath,
      sha256: sha,
      sizeBytes: size,
      localModifiedUtc: localMod,
      remoteFileId: json['remoteFileId'] as String?,
      remoteModifiedUtc:
          remoteModStr != null ? DateTime.tryParse(remoteModStr)?.toUtc() : null,
      lastSyncedSha256: json['lastSyncedSha256'] as String?,
    );
  }
}

/// Persistent sync manifest stored at `<data_root>/cloud_sync_manifest.json`.
class CloudSyncManifest {
  static const String fileName = 'cloud_sync_manifest.json';
  static const int defaultMaxSaveStateBytes = 32 * 1024 * 1024;

  final Map<String, CloudSyncManifestEntry> entries;
  final Set<String> pendingUploads;
  DateTime? lastSyncUtc;
  bool autoSync;
  bool includeSaveStates;
  int maxSaveStateBytes;

  CloudSyncManifest({
    Map<String, CloudSyncManifestEntry>? entries,
    Set<String>? pendingUploads,
    this.lastSyncUtc,
    this.autoSync = true,
    this.includeSaveStates = false,
    this.maxSaveStateBytes = defaultMaxSaveStateBytes,
  })  : entries = entries ?? <String, CloudSyncManifestEntry>{},
        pendingUploads = pendingUploads ?? <String>{};

  int get totalSyncedFiles => entries.length;

  int get totalSyncedBytes =>
      entries.values.fold<int>(0, (acc, e) => acc + e.sizeBytes);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': 1,
        if (lastSyncUtc != null)
          'lastSyncUtc': lastSyncUtc!.toUtc().toIso8601String(),
        'autoSync': autoSync,
        'includeSaveStates': includeSaveStates,
        'maxSaveStateBytes': maxSaveStateBytes,
        'pendingUploads': pendingUploads.toList()..sort(),
        'entries': entries.map(
          (key, value) => MapEntry<String, dynamic>(key, value.toJson()),
        ),
      };

  static CloudSyncManifest fromJson(Map<String, dynamic> json) {
    final entries = <String, CloudSyncManifestEntry>{};
    final rawEntries = json['entries'];
    if (rawEntries is Map) {
      rawEntries.forEach((dynamic key, dynamic value) {
        if (value is Map<String, dynamic>) {
          final parsed = CloudSyncManifestEntry.fromJson(value);
          if (parsed != null) {
            entries[parsed.relativePath] = parsed;
          }
        } else if (value is Map) {
          final parsed = CloudSyncManifestEntry.fromJson(
            value.map<String, dynamic>(
              (dynamic k, dynamic v) => MapEntry(k.toString(), v),
            ),
          );
          if (parsed != null) {
            entries[parsed.relativePath] = parsed;
          }
        }
      });
    }

    final pending = <String>{};
    final rawPending = json['pendingUploads'];
    if (rawPending is List) {
      for (final item in rawPending) {
        if (item is String && item.isNotEmpty) {
          pending.add(item);
        }
      }
    }

    final lastSyncStr = json['lastSyncUtc'] as String?;
    return CloudSyncManifest(
      entries: entries,
      pendingUploads: pending,
      lastSyncUtc:
          lastSyncStr != null ? DateTime.tryParse(lastSyncStr)?.toUtc() : null,
      autoSync: (json['autoSync'] as bool?) ?? true,
      includeSaveStates: (json['includeSaveStates'] as bool?) ?? false,
      maxSaveStateBytes:
          (json['maxSaveStateBytes'] as num?)?.toInt() ??
              defaultMaxSaveStateBytes,
    );
  }

  static File _manifestFile(String dataRootDir) =>
      File('$dataRootDir${Platform.pathSeparator}$fileName');

  static Future<CloudSyncManifest> load(String dataRootDir) async {
    final file = _manifestFile(dataRootDir);
    if (!file.existsSync()) {
      return CloudSyncManifest();
    }
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return CloudSyncManifest();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return CloudSyncManifest.fromJson(decoded);
      }
    } catch (_) {
      // Corrupt manifest falls back to a fresh state safely.
    }
    return CloudSyncManifest();
  }

  Future<void> save(String dataRootDir) async {
    final dir = Directory(dataRootDir);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final file = _manifestFile(dataRootDir);
    final tmp = File('${file.path}.tmp');
    final encoded = const JsonEncoder.withIndent('  ').convert(toJson());
    await tmp.writeAsString(encoded, flush: true);
    await tmp.rename(file.path);
  }
}
