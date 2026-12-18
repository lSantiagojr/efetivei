import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

enum DriveIssue {
  unavailable,
  expired,
  quota,
  denied,
  missing,
  trashed,
  network,
  canceled,
}

class DriveFailure implements Exception {
  const DriveFailure(this.issue);
  final DriveIssue issue;
}

abstract interface class DriveAuthorization {
  String? get ownerId;
  bool get connected;
  Future<void> connect();
  Future<void> disconnect();
  Future<String> token({String? rejected});
}

abstract interface class AppDataAuthorization implements DriveAuthorization {
  bool get available;
  Future<void> restore();
  void clear();
}

class UploadCancellation {
  final _signal = Completer<void>();
  void cancel() {
    if (!_signal.isCompleted) _signal.complete();
  }

  void check() {
    if (_signal.isCompleted) throw const DriveFailure(DriveIssue.canceled);
  }
}

class DriveUpload {
  Uri? _session;
}

class DriveClient {
  DriveClient(this._http, this.authorization);
  final http.Client _http;
  final DriveAuthorization authorization;
  static const _host = 'www.googleapis.com';
  static const _folderType = 'application/vnd.google-apps.folder';
  static final fileIdPattern = RegExp(r'^[A-Za-z0-9_-]{10,128}$');
  static const _timeout = Duration(seconds: 35);

  Uri _api(String path, [Map<String, String>? query]) =>
      Uri.https(_host, '/drive/v3/$path', query);

  Future<http.StreamedResponse> _send(
    String method,
    Uri url, {
    String? owner,
    String? rejected,
    Map<String, String> headers = const {},
    List<int> body = const [],
    UploadCancellation? cancel,
  }) async {
    String? token;
    if (owner != null) {
      if (owner != authorization.ownerId) {
        throw const DriveFailure(DriveIssue.denied);
      }
      token = await authorization.token(rejected: rejected);
      if (owner != authorization.ownerId) {
        throw const DriveFailure(DriveIssue.denied);
      }
    }
    cancel?.check();
    final request =
        http.AbortableRequest(method, url, abortTrigger: cancel?._signal.future)
          ..followRedirects = owner == null
          ..headers.addAll({
            if (token != null) 'Authorization': 'Bearer $token',
            ...headers,
          })
          ..bodyBytes = body;
    try {
      final response = await _http.send(request).timeout(_timeout);
      if (response.statusCode == 401 && token != null && rejected == null) {
        await response.stream.listen(null).cancel();
        return await _send(
          method,
          url,
          owner: owner,
          rejected: token,
          headers: headers,
          body: body,
          cancel: cancel,
        );
      }
      return response;
    } on DriveFailure {
      rethrow;
    } on Exception {
      cancel?.check();
      throw const DriveFailure(DriveIssue.network);
    }
  }

  Future<http.Response> _request(
    String owner,
    String method,
    Uri url, {
    Map<String, Object>? json,
    String? range,
    List<int> body = const [],
    Map<String, String> headers = const {},
    UploadCancellation? cancel,
  }) async {
    try {
      return await http.Response.fromStream(
        await _send(
          method,
          url,
          owner: owner,
          cancel: cancel,
          headers: {
            ...headers,
            if (json != null) 'Content-Type': 'application/json; charset=UTF-8',
            'Content-Range': ?range,
          },
          body: json == null ? body : utf8.encode(jsonEncode(json)),
        ),
      ).timeout(_timeout);
    } on DriveFailure {
      rethrow;
    } on Exception {
      cancel?.check();
      throw const DriveFailure(DriveIssue.network);
    }
  }

  void _require(http.Response res) {
    throw DriveFailure(switch (res.statusCode) {
      401 => DriveIssue.expired,
      404 || 410 => DriveIssue.missing,
      403 when res.body.contains('storageQuotaExceeded') => DriveIssue.quota,
      507 => DriveIssue.quota,
      403 => DriveIssue.denied,
      _ => DriveIssue.network,
    });
  }

  void _ok(http.Response res) {
    if (res.statusCode < 200 || res.statusCode >= 300) _require(res);
  }

  Map<String, dynamic> _object(http.Response res) {
    _ok(res);
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<String> newFileId(String owner, {String space = 'drive'}) async {
    final res = await _request(
      owner,
      'GET',
      _api('files/generateIds', {'count': '1', 'space': space}),
    );
    return (_object(res)['ids'] as List).single as String;
  }

  Future<List<({String id, String name})>> listAppData(
    String owner,
    String prefix,
  ) async {
    if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(prefix)) {
      throw ArgumentError.value(prefix);
    }
    final files = <({String id, String name})>[];
    String? page;
    do {
      final result = _object(
        await _request(
          owner,
          'GET',
          _api('files', {
            'spaces': 'appDataFolder',
            'q': "trashed = false and name contains '$prefix'",
            'fields': 'nextPageToken,files(id,name)',
            'pageSize': '1000',
            'pageToken': ?page,
          }),
        ),
      );
      for (final file in result['files'] as List) {
        final id = file['id'] as String, name = file['name'] as String;
        if (name.startsWith(prefix) && fileIdPattern.hasMatch(id)) {
          files.add((id: id, name: name));
        }
      }
      page = result['nextPageToken'] as String?;
    } while (page != null);
    return files;
  }

  Future<String> _folder(String owner) async {
    final res = await _request(
      owner,
      'GET',
      _api('files', {
        'q':
            "name = 'Efetivei' and mimeType = '$_folderType' and "
            "'root' in parents and trashed = false",
        'fields': 'files(id)',
        'pageSize': '1',
      }),
    );
    final files = _object(res)['files'] as List;
    if (files.isNotEmpty) return files.first['id'] as String;
    final created = await _request(
      owner,
      'POST',
      _api('files', {'fields': 'id'}),
      json: {'name': 'Efetivei', 'mimeType': _folderType},
    );
    return _object(created)['id'] as String;
  }

  Future<void> upload({
    required String owner,
    required String id,
    required String name,
    required Uint8List bytes,
    required DriveUpload upload,
    required UploadCancellation cancel,
    required void Function(double) progress,
    String? parent,
    String mimeType = 'application/pdf',
  }) async {
    cancel.check();
    final total = bytes.length;
    if (total == 0) throw const FormatException();
    var offset = 0;
    if (upload._session case final session?) {
      final status = await _request(
        owner,
        'PUT',
        session,
        range: 'bytes */$total',
        cancel: cancel,
      );
      switch (status.statusCode) {
        case 200 || 201:
          await _checkCompletedUpload(owner, id, total, cancel);
          progress(1);
          return;
        case 308:
          offset = _received(status, total);
        case 404 || 410:
          upload._session = null;
        default:
          _require(status);
      }
    }
    if (upload._session == null) {
      final folder = parent ?? await _folder(owner);
      final started = await _request(
        owner,
        'POST',
        Uri.https(_host, '/upload/drive/v3/files', {
          'uploadType': 'resumable',
          'fields': 'id',
        }),
        headers: {
          'X-Upload-Content-Type': mimeType,
          'X-Upload-Content-Length': '$total',
        },
        json: {
          'id': id,
          'name': name,
          'parents': [folder],
          'mimeType': mimeType,
        },
        cancel: cancel,
      );
      if (started.statusCode == 409) {
        await _checkCompletedUpload(owner, id, total, cancel);
        progress(1);
        return;
      }
      _ok(started);
      final session = Uri.tryParse(started.headers['location'] ?? '');
      if (session == null ||
          session.scheme != 'https' ||
          session.host != _host ||
          session.userInfo.isNotEmpty ||
          session.hasPort) {
        throw const DriveFailure(DriveIssue.network);
      }
      upload._session = session;
    }
    if (offset < total) progress(offset / total);
    while (offset < total) {
      final end = min(offset + 512 * 1024, total);
      final range = 'bytes $offset-${end - 1}/$total';
      final res = await _request(
        owner,
        'PUT',
        upload._session!,
        range: range,
        body: Uint8List.sublistView(bytes, offset, end),
        cancel: cancel,
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        progress(1);
        return;
      }
      if (res.statusCode != 308) {
        if (res.statusCode >= 400 && res.statusCode < 500) {
          upload._session = null;
        }
        _require(res);
      }
      final received = _received(res, total);
      if (received <= offset || received > end) {
        throw const DriveFailure(DriveIssue.network);
      }
      offset = received;
      if (offset < total) progress(offset / total);
    }
    await _checkCompletedUpload(owner, id, total, cancel);
    progress(1);
  }

  Future<void> _checkCompletedUpload(
    String owner,
    String id,
    int total,
    UploadCancellation cancel,
  ) async {
    final existing = _object(
      await _request(
        owner,
        'GET',
        _api('files/$id', {'fields': 'size,trashed'}),
        cancel: cancel,
      ),
    );
    if (existing['trashed'] == true) {
      throw const DriveFailure(DriveIssue.trashed);
    }
    if (existing['size'] != '$total') {
      throw const DriveFailure(DriveIssue.missing);
    }
  }

  int _received(http.Response res, int total) {
    final header = res.headers['range'];
    if (header == null) return 0;
    final match = RegExp(r'^bytes=0-(\d+)$').firstMatch(header);
    final last = int.tryParse(match?.group(1) ?? '');
    if (last == null || last >= total) {
      throw const DriveFailure(DriveIssue.network);
    }
    return last + 1;
  }

  Future<void> rename(String owner, String id, String name) async {
    _ok(
      await _request(owner, 'PATCH', _api('files/$id'), json: {'name': name}),
    );
  }

  Future<void> trash(String owner, String id) async {
    final res = await _request(
      owner,
      'PATCH',
      _api('files/$id'),
      json: {'trashed': true},
    );
    if (res.statusCode != 404) _ok(res);
  }

  Future<void> allowLink(String owner, String id) async {
    final permissions = await _publicPermissions(owner, id);
    if (permissions.isEmpty) {
      _ok(
        await _request(
          owner,
          'POST',
          _api('files/$id/permissions'),
          json: {
            'type': 'anyone',
            'role': 'reader',
            'allowFileDiscovery': false,
          },
        ),
      );
      return;
    }
    for (final permission in permissions) {
      if (permission.role == 'reader' && permission.discoverable != true) {
        continue;
      }
      _ok(
        await _request(
          owner,
          'PATCH',
          _api('files/$id/permissions/${permission.id}'),
          json: {'role': 'reader', 'allowFileDiscovery': false},
        ),
      );
    }
  }

  Future<void> revokeLink(
    String owner,
    String id, {
    bool missingOk = true,
  }) async {
    for (final permission in await _publicPermissions(
      owner,
      id,
      missingOk: missingOk,
    )) {
      final res = await _request(
        owner,
        'DELETE',
        _api('files/$id/permissions/${permission.id}'),
      );
      if (res.statusCode != 404) _ok(res);
    }
  }

  Future<List<({String id, String? role, bool? discoverable})>>
  _publicPermissions(String owner, String id, {bool missingOk = false}) async {
    final permissions = <({String id, String? role, bool? discoverable})>[];
    String? page;
    do {
      final res = await _request(
        owner,
        'GET',
        _api('files/$id/permissions', {
          'fields':
              'nextPageToken,permissions(id,type,role,allowFileDiscovery)',
          'pageToken': ?page,
        }),
      );
      if (missingOk && res.statusCode == 404) return permissions;
      final result = _object(res);
      permissions.addAll([
        for (final p in result['permissions'] as List? ?? [])
          if (p['type'] == 'anyone')
            (
              id: p['id'] as String,
              role: p['role'] as String?,
              discoverable: p['allowFileDiscovery'] as bool?,
            ),
      ]);
      page = result['nextPageToken'] as String?;
    } while (page != null);
    return permissions;
  }

  Future<Uint8List> downloadOwned(String owner, String id, int limit) =>
      _download(
        _send('GET', _api('files/$id', {'alt': 'media'}), owner: owner),
        limit,
      );

  static String? sharedFileId(Uri link) {
    final parts = link.pathSegments;
    if (link.scheme != 'https' ||
        link.host != 'drive.google.com' ||
        link.userInfo.isNotEmpty ||
        link.hasPort ||
        parts.length != 4 ||
        parts[0] != 'file' ||
        parts[1] != 'd' ||
        parts[3] != 'view' ||
        !fileIdPattern.hasMatch(parts[2])) {
      return null;
    }
    return parts[2];
  }

  Future<Uint8List> downloadShared(Uri link, int limit) async {
    final id = sharedFileId(link);
    if (id == null) throw const DriveFailure(DriveIssue.missing);
    final key = link.queryParameters['resourcekey'];
    return _download(
      _send(
        'GET',
        Uri.https('drive.usercontent.google.com', '/download', {
          'id': id,
          'export': 'download',
          'confirm': 't',
          'resourcekey': ?key,
        }),
      ),
      limit,
      shared: true,
    );
  }

  Future<Uint8List> _download(
    Future<http.StreamedResponse> request,
    int limit, {
    bool shared = false,
  }) async {
    try {
      final res = await request;
      final html =
          res.headers['content-type']?.startsWith('text/html') ?? false;
      if (res.statusCode != 200 || (shared && html)) {
        await res.stream.listen(null).cancel();
        throw DriveFailure(switch (res.statusCode) {
          401 => shared ? DriveIssue.missing : DriveIssue.expired,
          403 => shared ? DriveIssue.missing : DriveIssue.denied,
          200 || 404 || 410 => DriveIssue.missing,
          _ => DriveIssue.network,
        });
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in res.stream.timeout(_timeout)) {
        if (bytes.length + chunk.length > limit) throw const FormatException();
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    } on DriveFailure {
      rethrow;
    } on FormatException {
      rethrow;
    } on Exception {
      throw const DriveFailure(DriveIssue.network);
    }
  }
}
