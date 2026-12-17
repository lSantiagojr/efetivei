import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

enum SyncIssue { corrupt, newerVersion, accountChanged, tooLarge }

class SyncFailure implements Exception {
  const SyncFailure(this.issue);
  final SyncIssue issue;
}

typedef SyncFile = ({String id, String name});

abstract interface class SyncDrive {
  String? get owner;
  bool get available;
  Future<void> authorize({required bool interactive});
  void clear();
  Future<List<SyncFile>> list(String owner);
  Future<Uint8List> read(String owner, SyncFile file);
  Future<void> write(String owner, String name, Uint8List bytes);
}

class SyncRecord implements Comparable<SyncRecord> {
  const SyncRecord(
    this.table,
    this.id,
    this.updatedAt,
    this.deletedAt,
    this.data, {
    this.localEdit,
  });
  final String table, id;
  final int updatedAt;
  final int? deletedAt;
  final Map<String, Object?> data;
  final int? localEdit;

  String get key => jsonEncode([
    table,
    switch (table) {
      'preferences' => data['name'],
      'mock_answers' => [data['mock_id'], data['position']],
      _ => id,
    },
  ]);

  Map<String, Object?> toJson() => {
    'table': table,
    'id': id,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
    'data': data,
  };

  factory SyncRecord.fromJson(Object? value) {
    if (value
        case {
          'table': final String table,
          'id': final String id,
          'updated_at': final int updated,
          'deleted_at': final Object? deleted,
          'data': final Map<String, Object?> data,
        }
        when id.isNotEmpty &&
            updated >= 0 &&
            updated <= 8640000000000000 &&
            (deleted == null || deleted is int && deleted == updated)) {
      return SyncRecord(table, id, updated, deleted as int?, {
        for (final k in data.keys.toList()..sort()) k: data[k],
      });
    }
    throw const FormatException();
  }

  @override
  int compareTo(SyncRecord other) {
    final time = updatedAt.compareTo(other.updatedAt);
    if (time != 0) return time;
    final deleted = (deletedAt == null ? 0 : 1).compareTo(
      other.deletedAt == null ? 0 : 1,
    );
    if (deleted != 0) return deleted;
    return jsonEncode(toJson()).compareTo(jsonEncode(other.toJson()));
  }
}

void keepNewest(Map<String, SyncRecord> into, SyncRecord record) {
  final previous = into[record.key];
  if (previous == null || record.compareTo(previous) > 0) {
    into[record.key] = record;
  }
}

abstract interface class SyncStore {
  Future<SyncSettings> settings();
  Future<void> saveSettings(SyncSettings value);
  void validate(SyncRecord record, String owner);
  Future<List<SyncRecord>> merge(
    String owner,
    Map<String, SyncRecord> remote,
    void Function() checkAccount,
  );
}

typedef SyncSettings = ({String? owner, bool enabled, DateTime? lastSuccess});

class SyncEngine {
  SyncEngine(this.drive, this.store);
  final SyncDrive drive;
  final SyncStore store;
  static const prefix = 'efetivei-sync-';
  static const schemaVersion = 1;

  static Uint8List encode(String owner, List<SyncRecord> records) =>
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'schemaVersion': schemaVersion,
            'ownerGoogleSub': owner,
            'records': [
              for (final record in [
                ...records,
              ]..sort((a, b) => a.key.compareTo(b.key)))
                record.toJson(),
            ],
          }),
        ),
      );

  static String fileName(Uint8List bytes) =>
      '$prefix${sha256.convert(bytes)}.json';

  Iterable<SyncRecord> _decode(
    String owner,
    SyncFile file,
    Uint8List bytes,
  ) sync* {
    try {
      if (file.name != fileName(bytes)) throw const FormatException();
      final doc = jsonDecode(utf8.decode(bytes));
      if (doc is Map &&
          doc['schemaVersion'] is int &&
          (doc['schemaVersion'] as int) > schemaVersion) {
        throw const SyncFailure(SyncIssue.newerVersion);
      }
      if (doc is! Map ||
          doc['schemaVersion'] is! int ||
          doc['schemaVersion'] != schemaVersion ||
          doc['ownerGoogleSub'] != owner ||
          doc['records'] is! List) {
        throw const FormatException();
      }
      final keys = <String>{};
      for (final value in doc['records'] as List) {
        final record = SyncRecord.fromJson(value);
        store.validate(record, owner);
        if (!keys.add(record.key)) throw const FormatException();
        yield record;
      }
    } on FormatException {
      throw const SyncFailure(SyncIssue.corrupt);
    }
  }

  Future<void> run(
    String owner, {
    required bool interactive,
    required void Function() checkAccount,
    required Future<void> Function() afterMerge,
  }) async {
    checkAccount();
    await drive.authorize(interactive: interactive);
    final remote = <String, SyncRecord>{};
    final files = await drive.list(owner);
    for (final file in files) {
      checkAccount();
      final bytes = await drive.read(owner, file);
      for (final record in _decode(owner, file, bytes)) {
        keepNewest(remote, record);
      }
    }
    checkAccount();
    final outgoing = await store.merge(owner, remote, checkAccount);
    await afterMerge();
    checkAccount();
    if (outgoing.isEmpty) return;
    final bytes = encode(owner, outgoing);
    await drive.write(owner, fileName(bytes), bytes);
    checkAccount();
  }
}
