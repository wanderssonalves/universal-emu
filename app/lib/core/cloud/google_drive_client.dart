import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const String kDriveApiBaseUrl = 'https://www.googleapis.com/drive/v3';
const String kDriveUploadBaseUrl = 'https://www.googleapis.com/upload/drive/v3';
const String kDriveFolderMimeType = 'application/vnd.google-apps.folder';

/// Metadata for a file stored in Google Drive (or a fake test double).
class CloudDriveFile {
  final String id;
  final String name;
  final int sizeBytes;
  final DateTime modifiedTimeUtc;
  final Map<String, String> appProperties;
  final String? mimeType;
  final String? parentId;

  const CloudDriveFile({
    required this.id,
    required this.name,
    required this.sizeBytes,
    required this.modifiedTimeUtc,
    this.appProperties = const <String, String>{},
    this.mimeType,
    this.parentId,
  });

  String? get sha256 => appProperties['ue_sha256'];
  String? get deviceName => appProperties['ue_device'];

  bool get isFolder => mimeType == kDriveFolderMimeType;

  static CloudDriveFile fromDriveJson(Map<String, dynamic> json) {
    final rawProps = json['appProperties'];
    final props = <String, String>{};
    if (rawProps is Map) {
      rawProps.forEach((dynamic k, dynamic v) {
        if (v != null) {
          props[k.toString()] = v.toString();
        }
      });
    }
    final rawParents = json['parents'];
    String? parentId;
    if (rawParents is List && rawParents.isNotEmpty) {
      parentId = rawParents.first?.toString();
    }
    final sizeRaw = json['size'];
    final sizeBytes = sizeRaw is num
        ? sizeRaw.toInt()
        : int.tryParse(sizeRaw?.toString() ?? '') ?? 0;
    final modRaw = json['modifiedTime'] as String?;
    final modifiedUtc = (modRaw != null ? DateTime.tryParse(modRaw) : null)
            ?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    return CloudDriveFile(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      sizeBytes: sizeBytes,
      modifiedTimeUtc: modifiedUtc,
      appProperties: Map<String, String>.unmodifiable(props),
      mimeType: json['mimeType'] as String?,
      parentId: parentId,
    );
  }
}

/// Error returned by [CloudDriveApi] implementations.
class CloudDriveException implements Exception {
  final String message;
  final int? statusCode;
  final bool isNetworkError;

  const CloudDriveException(
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
  });

  @override
  String toString() => statusCode != null
      ? 'CloudDriveException($statusCode): $message'
      : 'CloudDriveException: $message';
}

/// Abstract cloud storage contract implemented by [GoogleDriveClient] and
/// test doubles.
abstract class CloudDriveApi {
  Future<String> ensureFolderPath(List<String> segments);

  Future<List<CloudDriveFile>> listFiles(String folderId);

  Future<CloudDriveFile> uploadFile({
    required String parentFolderId,
    required String name,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  });

  Future<CloudDriveFile> updateFile({
    required String fileId,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  });

  Future<Uint8List> downloadFile(String fileId);

  Future<void> deleteFile(String fileId);
}

typedef AccessTokenProvider = Future<String> Function();
typedef RetryDelayFn = Future<void> Function(Duration delay);

/// Concrete Google Drive API v3 client using only `dart:io` [HttpClient].
class GoogleDriveClient implements CloudDriveApi {
  static const String _kFileFields =
      'id,name,size,modifiedTime,mimeType,parents,appProperties';

  final AccessTokenProvider _accessTokenProvider;
  final AccessTokenProvider? _onUnauthorizedRefresh;
  final HttpClient Function() _httpClientFactory;
  final String _apiBaseUrl;
  final String _uploadBaseUrl;
  final int _maxRetries;
  final Duration _initialBackoff;
  final RetryDelayFn _delayFn;
  final Duration _requestTimeout;

  final Map<String, String> _folderIdCache = <String, String>{};

  GoogleDriveClient({
    required AccessTokenProvider accessTokenProvider,
    AccessTokenProvider? onUnauthorizedRefresh,
    HttpClient Function()? httpClientFactory,
    String apiBaseUrl = kDriveApiBaseUrl,
    String uploadBaseUrl = kDriveUploadBaseUrl,
    int maxRetries = 4,
    Duration initialBackoff = const Duration(milliseconds: 300),
    RetryDelayFn? delayFn,
    Duration requestTimeout = const Duration(seconds: 30),
  })  : _accessTokenProvider = accessTokenProvider,
        _onUnauthorizedRefresh = onUnauthorizedRefresh,
        _httpClientFactory = httpClientFactory ?? HttpClient.new,
        _apiBaseUrl = apiBaseUrl,
        _uploadBaseUrl = uploadBaseUrl,
        _maxRetries = maxRetries,
        _initialBackoff = initialBackoff,
        _delayFn = delayFn ?? Future<void>.delayed,
        _requestTimeout = requestTimeout;

  void clearFolderCache() => _folderIdCache.clear();

  @override
  Future<String> ensureFolderPath(List<String> segments) async {
    String? parentId;
    final pathParts = <String>[];

    for (final raw in segments) {
      final seg = raw.trim();
      if (seg.isEmpty) continue;
      pathParts.add(seg);
      final cacheKey = pathParts.join('/');
      final cached = _folderIdCache[cacheKey];
      if (cached != null && cached.isNotEmpty) {
        parentId = cached;
        continue;
      }

      final existingId = await _findFolder(seg, parentId: parentId);
      if (existingId != null) {
        _folderIdCache[cacheKey] = existingId;
        parentId = existingId;
      } else {
        final createdId = await _createFolder(seg, parentId: parentId);
        _folderIdCache[cacheKey] = createdId;
        parentId = createdId;
      }
    }

    if (parentId == null) {
      throw const CloudDriveException('Caminho de pasta remoto vazio.');
    }
    return parentId;
  }

  @override
  Future<List<CloudDriveFile>> listFiles(String folderId) async {
    final results = <CloudDriveFile>[];
    String? pageToken;
    final escapedId = _escapeQueryValue(folderId);

    do {
      final uri = Uri.parse('$_apiBaseUrl/files').replace(
        queryParameters: <String, String>{
          'q': "'$escapedId' in parents and trashed = false",
          'spaces': 'drive',
          'fields': 'nextPageToken,files($_kFileFields)',
          'pageSize': '100',
          if (pageToken != null) 'pageToken': pageToken,
        },
      );
      final response = await _sendWithRetry(method: 'GET', uri: uri);
      final decoded = _decodeJsonMap(response.bodyBytes);
      final files = decoded['files'];
      if (files is List) {
        for (final item in files) {
          if (item is Map<String, dynamic>) {
            results.add(CloudDriveFile.fromDriveJson(item));
          } else if (item is Map) {
            results.add(
              CloudDriveFile.fromDriveJson(
                item.map<String, dynamic>(
                  (dynamic k, dynamic v) => MapEntry(k.toString(), v),
                ),
              ),
            );
          }
        }
      }
      pageToken = decoded['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);

    return results;
  }

  @override
  Future<CloudDriveFile> uploadFile({
    required String parentFolderId,
    required String name,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  }) async {
    final uri = Uri.parse('$_uploadBaseUrl/files').replace(
      queryParameters: const <String, String>{
        'uploadType': 'multipart',
        'fields': _kFileFields,
      },
    );
    final metadata = <String, dynamic>{
      'name': name,
      'parents': <String>[parentFolderId],
      if (appProperties.isNotEmpty) 'appProperties': appProperties,
    };
    final multipart = _buildMultipartBody(metadata, bytes);
    final response = await _sendWithRetry(
      method: 'POST',
      uri: uri,
      contentType: 'multipart/related; boundary=${multipart.boundary}',
      bodyBytes: multipart.body,
    );
    return CloudDriveFile.fromDriveJson(_decodeJsonMap(response.bodyBytes));
  }

  @override
  Future<CloudDriveFile> updateFile({
    required String fileId,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  }) async {
    final encodedId = Uri.encodeComponent(fileId);
    final uri = Uri.parse('$_uploadBaseUrl/files/$encodedId').replace(
      queryParameters: const <String, String>{
        'uploadType': 'multipart',
        'fields': _kFileFields,
      },
    );
    final metadata = <String, dynamic>{
      if (appProperties.isNotEmpty) 'appProperties': appProperties,
    };
    final multipart = _buildMultipartBody(metadata, bytes);
    final response = await _sendWithRetry(
      method: 'PATCH',
      uri: uri,
      contentType: 'multipart/related; boundary=${multipart.boundary}',
      bodyBytes: multipart.body,
    );
    return CloudDriveFile.fromDriveJson(_decodeJsonMap(response.bodyBytes));
  }

  @override
  Future<Uint8List> downloadFile(String fileId) async {
    final encodedId = Uri.encodeComponent(fileId);
    final uri = Uri.parse('$_apiBaseUrl/files/$encodedId').replace(
      queryParameters: const <String, String>{'alt': 'media'},
    );
    final response = await _sendWithRetry(method: 'GET', uri: uri);
    return response.bodyBytes;
  }

  @override
  Future<void> deleteFile(String fileId) async {
    final encodedId = Uri.encodeComponent(fileId);
    final uri = Uri.parse('$_apiBaseUrl/files/$encodedId');
    await _sendWithRetry(method: 'DELETE', uri: uri);
  }

  Future<String?> _findFolder(String name, {String? parentId}) async {
    final escapedName = _escapeQueryValue(name);
    final parentClause = parentId != null
        ? "'${_escapeQueryValue(parentId)}' in parents and "
        : "'root' in parents and ";
    final query =
        "${parentClause}name = '$escapedName' and mimeType = '$kDriveFolderMimeType' and trashed = false";

    final uri = Uri.parse('$_apiBaseUrl/files').replace(
      queryParameters: <String, String>{
        'q': query,
        'spaces': 'drive',
        'fields': 'files(id,name)',
        'pageSize': '1',
      },
    );
    final response = await _sendWithRetry(method: 'GET', uri: uri);
    final decoded = _decodeJsonMap(response.bodyBytes);
    final files = decoded['files'];
    if (files is List && files.isNotEmpty) {
      final first = files.first;
      if (first is Map && first['id'] != null) {
        return first['id'].toString();
      }
    }
    return null;
  }

  Future<String> _createFolder(String name, {String? parentId}) async {
    final uri = Uri.parse('$_apiBaseUrl/files').replace(
      queryParameters: const <String, String>{'fields': 'id,name'},
    );
    final payload = <String, dynamic>{
      'name': name,
      'mimeType': kDriveFolderMimeType,
      if (parentId != null) 'parents': <String>[parentId],
    };
    final bodyBytes = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    final response = await _sendWithRetry(
      method: 'POST',
      uri: uri,
      contentType: 'application/json; charset=utf-8',
      bodyBytes: bodyBytes,
    );
    final decoded = _decodeJsonMap(response.bodyBytes);
    final id = decoded['id']?.toString();
    if (id == null || id.isEmpty) {
      throw const CloudDriveException('Falha ao criar pasta no Google Drive.');
    }
    return id;
  }

  ({String boundary, Uint8List body}) _buildMultipartBody(
    Map<String, dynamic> metadata,
    Uint8List fileBytes,
  ) {
    final boundary = 'ue_sync_${DateTime.now().microsecondsSinceEpoch}';
    final builder = BytesBuilder(copy: false);
    final metaJson = jsonEncode(metadata);

    builder.add(utf8.encode('--$boundary\r\n'));
    builder.add(utf8.encode('Content-Type: application/json; charset=UTF-8\r\n\r\n'));
    builder.add(utf8.encode(metaJson));
    builder.add(utf8.encode('\r\n--$boundary\r\n'));
    builder.add(utf8.encode('Content-Type: application/octet-stream\r\n\r\n'));
    builder.add(fileBytes);
    builder.add(utf8.encode('\r\n--$boundary--\r\n'));

    return (boundary: boundary, body: builder.takeBytes());
  }

  Future<_HttpResult> _sendWithRetry({
    required String method,
    required Uri uri,
    String? contentType,
    Uint8List? bodyBytes,
  }) async {
    var attempt = 0;
    var refreshedOn401 = false;
    String? forcedToken;
    while (true) {
      attempt++;
      final token = forcedToken ?? await _accessTokenProvider();
      forcedToken = null;
      final client = _httpClientFactory();
      try {
        final request = await client.openUrl(method, uri).timeout(_requestTimeout);
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        if (contentType != null) {
          request.headers.set(HttpHeaders.contentTypeHeader, contentType);
        }
        if (bodyBytes != null) {
          request.contentLength = bodyBytes.length;
          request.add(bodyBytes);
        }
        final response = await request.close().timeout(_requestTimeout);
        final data = await _readAllBytes(response);
        final status = response.statusCode;

        if (status >= 200 && status < 300) {
          return _HttpResult(statusCode: status, bodyBytes: data);
        }

        if (status == 401 &&
            !refreshedOn401 &&
            _onUnauthorizedRefresh != null) {
          refreshedOn401 = true;
          forcedToken = await _onUnauthorizedRefresh();
          continue;
        }

        final retryable = status == 429 || (status >= 500 && status < 600);
        if (retryable && attempt <= _maxRetries) {
          final delay = _computeBackoff(attempt, response.headers.value('retry-after'));
          await _delayFn(delay);
          continue;
        }

        final bodyText = utf8.decode(data, allowMalformed: true);
        throw CloudDriveException(
          'Google Drive HTTP $status: $bodyText',
          statusCode: status,
        );
      } on CloudDriveException {
        rethrow;
      } on SocketException catch (e) {
        if (attempt <= _maxRetries) {
          await _delayFn(_computeBackoff(attempt, null));
          continue;
        }
        throw CloudDriveException(
          'Erro de rede ao conectar ao Google Drive: ${e.message}',
          isNetworkError: true,
        );
      } on TimeoutException catch (_) {
        if (attempt <= _maxRetries) {
          await _delayFn(_computeBackoff(attempt, null));
          continue;
        }
        throw const CloudDriveException(
          'Tempo esgotado na comunicação com o Google Drive.',
          isNetworkError: true,
        );
      } on HttpException catch (e) {
        if (attempt <= _maxRetries) {
          await _delayFn(_computeBackoff(attempt, null));
          continue;
        }
        throw CloudDriveException(
          'Erro HTTP no Google Drive: ${e.message}',
          isNetworkError: true,
        );
      } finally {
        client.close(force: true);
      }
    }
  }

  Duration _computeBackoff(int attempt, String? retryAfterHeader) {
    if (retryAfterHeader != null) {
      final seconds = int.tryParse(retryAfterHeader.trim());
      if (seconds != null && seconds > 0) {
        final capped = min(seconds, 16);
        return Duration(seconds: capped);
      }
    }
    final factor = 1 << (attempt - 1);
    return Duration(milliseconds: _initialBackoff.inMilliseconds * factor);
  }

  Future<Uint8List> _readAllBytes(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Map<String, dynamic> _decodeJsonMap(Uint8List bytes) {
    if (bytes.isEmpty) return <String, dynamic>{};
    final text = utf8.decode(bytes);
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return <String, dynamic>{};
  }

  String _escapeQueryValue(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
}

class _HttpResult {
  final int statusCode;
  final Uint8List bodyBytes;

  const _HttpResult({required this.statusCode, required this.bodyBytes});
}
