import 'dart:typed_data';

import '../../../core/drive/drive_client.dart';
import '../domain/sync_engine.dart';

class AppDataDrive implements SyncDrive {
  AppDataDrive(this._client, this._authorization, this._reserve);
  final DriveClient _client;
  final AppDataAuthorization _authorization;
  final Future<String> Function(
    String owner,
    String name,
    Future<String> Function() allocate,
  )
  _reserve;
  (String, String, String)? _uploadKey;
  DriveUpload? _upload;
  static const _maxBatchBytes = 64 * 1024 * 1024;

  @override
  String? get owner => _authorization.ownerId;

  @override
  bool get available => _authorization.available;

  @override
  Future<void> authorize({required bool interactive}) =>
      interactive ? _authorization.connect() : _authorization.restore();

  @override
  void clear() {
    _authorization.clear();
    _uploadKey = null;
    _upload = null;
  }

  @override
  Future<List<SyncFile>> list(String owner) =>
      _client.listAppData(owner, SyncEngine.prefix);

  @override
  Future<Uint8List> read(String owner, SyncFile file) async {
    try {
      return await _client.downloadOwned(owner, file.id, _maxBatchBytes);
    } on FormatException {
      throw const SyncFailure(SyncIssue.tooLarge);
    }
  }

  @override
  Future<void> write(String owner, String name, Uint8List bytes) async {
    if (bytes.length > _maxBatchBytes) {
      throw const SyncFailure(SyncIssue.tooLarge);
    }
    final id = await _reserve(
      owner,
      name,
      () => _client.newFileId(owner, space: 'appDataFolder'),
    );
    final key = (owner, name, id);
    if (_uploadKey != key) {
      _uploadKey = key;
      _upload = DriveUpload();
    }
    await _client.upload(
      owner: owner,
      id: id,
      name: name,
      bytes: bytes,
      upload: _upload!,
      cancel: UploadCancellation(),
      progress: (_) {},
      parent: 'appDataFolder',
      mimeType: 'application/json',
    );
  }
}
