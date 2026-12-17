import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../domain/sync_engine.dart';
import 'sync_projection.dart';

typedef _Records = Map<String, SyncRecord>;
typedef _Baselines = Map<String, String>;
typedef AnnulledContent = Map<(String, int), String>;

class LocalSyncStore implements SyncStore {
  LocalSyncStore(
    this._db,
    this.clock, {
    this.prepareQuestions,
    this.loadAnnulled,
  });
  final AppDatabase _db;
  final DateTime Function() clock;
  final Future<void> Function()? prepareQuestions;
  final Future<AnnulledContent> Function()? loadAnnulled;

  static const _settingsKey = 'sync.settings';
  static const _sharedKey = 'sync.replica';

  @override
  Future<SyncSettings> settings() async {
    final raw = await _db.readSetting(_settingsKey);
    final value = raw == null ? const <String, Object?>{} : _object(raw);
    return (
      owner: value['owner'] as String?,
      enabled: value['enabled'] == true,
      lastSuccess: DateTime.tryParse(value['lastSuccess'] as String? ?? ''),
    );
  }

  @override
  Future<void> saveSettings(SyncSettings value) => _db.saveSetting(
    _settingsKey,
    jsonEncode({
      'owner': value.owner,
      'enabled': value.enabled,
      'lastSuccess': value.lastSuccess?.toUtc().toIso8601String(),
    }),
  );

  @override
  void validate(SyncRecord record, String owner) =>
      validateProjection(record, owner);

  Future<String> reserveUpload(
    String owner,
    String name,
    Future<String> Function() allocate,
  ) async {
    final key = 'sync.upload.${_ownerKey(owner)}';
    final saved = await _db.readSetting(key);
    final data = saved == null ? null : _object(saved);
    if (data?['name'] == name && data?['id'] is String) {
      return data!['id']! as String;
    }
    final id = await allocate();
    await _db.saveSetting(key, jsonEncode({'name': name, 'id': id}));
    return id;
  }

  static String _ownerKey(String owner) =>
      sha256.convert(utf8.encode(owner)).toString();

  static Map<String, Object?> _object(String json) =>
      jsonDecode(json) as Map<String, Object?>;

  static String _fingerprint(SyncRecord record) => sha256
      .convert(
        utf8.encode(
          jsonEncode([record.deletedAt != null, record.data, record.localEdit]),
        ),
      )
      .toString();

  Future<(_Records, _Baselines)> _readReplica(String key) async {
    final raw = await _db.readSetting(key);
    if (raw == null) return (<String, SyncRecord>{}, <String, String>{});
    final saved = _object(raw);
    final records = (saved['records'] as List).map(SyncRecord.fromJson);
    return (
      {for (final row in records) row.key: row},
      (saved['baseline']! as Map<String, Object?>).cast<String, String>(),
    );
  }

  Future<void> _saveReplica(String key, _Records records, _Records snapshot) =>
      _db.saveSetting(
        key,
        jsonEncode({
          'records': [for (final r in records.values) r.toJson()],
          'baseline': snapshot.map(
            (key, row) => MapEntry(key, _fingerprint(row)),
          ),
        }),
      );

  bool _isMaterial(SyncRecord row) => row.table == 'study_materials';

  @override
  Future<List<SyncRecord>> merge(
    String owner,
    Map<String, SyncRecord> remote,
    void Function() checkAccount,
  ) => _db.transaction(() async {
    try {
      final materialKey = 'sync.materials.${_ownerKey(owner)}';
      final (shared, sharedBaseline) = await _readReplica(_sharedKey);
      final (materials, materialBaseline) = await _readReplica(materialKey);
      final replica = {...shared, ...materials};
      final baseline = {...sharedBaseline, ...materialBaseline};
      if (await _db.practiceQuestions.count().getSingle() == 0 &&
          [...remote.values, ...replica.values].any(
            (row) => const {
              'bookmarks',
              'practice_attempts',
              'mock_answers',
            }.contains(row.table),
          )) {
        await prepareQuestions?.call();
      }
      final local = await _snapshot(owner);
      final observed = replica.values.fold(
        0,
        (stamp, r) => max(stamp, r.updatedAt),
      );
      for (final row in local.values) {
        final before = baseline[row.key];
        if (before == _fingerprint(row)) continue;
        final stamp = max(row.updatedAt, observed + 1);
        keepNewest(
          replica,
          SyncRecord(
            row.table,
            row.id,
            stamp,
            row.deletedAt == null ? null : stamp,
            row.data,
          ),
        );
      }
      for (final key in baseline.keys) {
        if (local.containsKey(key)) continue;
        final row = replica[key]!;
        if (row.deletedAt != null) continue;
        final stamp = max(clock().millisecondsSinceEpoch, observed + 1);
        replica[key] = SyncRecord(row.table, row.id, stamp, stamp, row.data);
      }
      for (final row in remote.values) {
        keepNewest(replica, row);
      }
      checkAccount();
      await _apply(owner, replica, local);
      final after = await _snapshot(owner);
      await _saveReplica(
        _sharedKey,
        Map.fromEntries(replica.entries.where((e) => !_isMaterial(e.value))),
        Map.fromEntries(after.entries.where((e) => !_isMaterial(e.value))),
      );
      await _saveReplica(
        materialKey,
        Map.fromEntries(replica.entries.where((e) => _isMaterial(e.value))),
        Map.fromEntries(after.entries.where((e) => _isMaterial(e.value))),
      );
      checkAccount();
      return [
        for (final row in replica.values)
          if (remote[row.key] == null || row.compareTo(remote[row.key]!) > 0)
            row,
      ];
    } on FormatException {
      throw const SyncFailure(SyncIssue.corrupt);
    }
  });

  Future<_Records> _snapshot(String owner) async {
    final records = <String, SyncRecord>{};
    for (final MapEntry(key: table, value: fields) in syncFields.entries) {
      final bookmarks = table == 'bookmarks';
      final columns = ['created_at', ...fields.keys]..sort();
      final rows = await _db
          .customSelect(
            bookmarks
                ? 'SELECT q.id, q.created_at, q.updated_at, q.bookmarked, '
                      'CAST(edit.value AS INTEGER) AS local_edit FROM practice_questions q '
                      'LEFT JOIN preferences edit ON edit.name = ? || q.id '
                      'WHERE q.bookmarked = 1 OR edit.id IS NOT NULL'
                : 'SELECT id, updated_at, deleted_at, ${columns.join(', ')} FROM $table'
                      '${table == 'study_materials' ? ' WHERE owner_google_sub = ? AND drive_id IS NOT NULL' : ''}',
            variables: [
              if (bookmarks) const Variable(bookmarkEditPrefix),
              if (table == 'study_materials') Variable(owner),
            ],
          )
          .get();
      for (final query in rows) {
        final row = query.data;
        final id = row['id'] as String;
        if (table == 'preferences' &&
                !syncedPreference(row['name'] as String) ||
            table == 'subjects' && seedSubjects.contains(id) ||
            table == 'topics' &&
                seedTopics.contains((row['subject_id'], row['name']))) {
          continue;
        }
        // A importação do banco renova as datas das questões, sem mexer na favorita.
        final deleted = row['deleted_at'] as int?;
        final localEdit = row['local_edit'] as int?;
        final stamp =
            localEdit ?? max(row['updated_at'] as int, deleted ?? 0) * 1000;
        final removed = bookmarks ? row['bookmarked'] == 0 : deleted != null;
        final record = SyncRecord(table, id, stamp, removed ? stamp : null, {
          for (final field in columns) field: row[field],
        }, localEdit: localEdit);
        keepNewest(records, record);
      }
    }
    return records;
  }

  Future<Set<String>> _ids(String table) async => {
    for (final row in await _db.customSelect('SELECT id FROM $table').get())
      row.read<String>('id'),
  };

  Future<void> _apply(String owner, _Records replica, _Records local) async {
    SyncRecord? bestGoal;
    for (final row in replica.values) {
      if (row.table != 'goals' ||
          row.deletedAt != null ||
          row.data['active'] != 1) {
        continue;
      }
      if (bestGoal == null || row.compareTo(bestGoal) > 0) bestGoal = row;
    }
    final activeGoal = bestGoal?.id;
    final subjects = {...seedSubjects};
    final goals = <String>{};
    for (final row in replica.values) {
      if (row.table == 'subjects') subjects.add(row.id);
      if (row.table == 'goals') goals.add(row.id);
    }
    for (final row in replica.values) {
      if ((row.table == 'topics' || row.table == 'goal_subjects') &&
              !subjects.contains(row.data['subject_id']) ||
          row.table == 'goal_subjects' &&
              !goals.contains(row.data['goal_id'])) {
        throw const FormatException();
      }
    }

    final questionIds = await _ids('practice_questions');
    final materialIds = await _ids('study_materials');
    final exams = {
      for (final row in replica.values.where((r) => r.table == 'mock_exams'))
        row.id: row,
    };
    final deferredExams = <String>{};
    final reconstructed = <String, String>{};
    AnnulledContent? annulled;
    for (final row in replica.values.where((r) => r.table == 'mock_answers')) {
      final question = row.data['question_id'] as String?;
      final mock = row.data['mock_id']! as String;
      if (!exams.containsKey(mock)) throw const FormatException();
      if (question != null) {
        if (!questionIds.contains(question)) deferredExams.add(mock);
      } else if (!local.containsKey(row.key)) {
        annulled ??= await loadAnnulled?.call() ?? {};
        final source = exams[mock]!.data['source_id'];
        final content = annulled[(source, row.data['position'])];
        if (content == null) {
          deferredExams.add(mock);
        } else {
          reconstructed[row.key] = content;
        }
      }
    }

    final tables = {for (final t in _db.allTables) t.actualTableName: t};
    for (final table in syncFields.keys) {
      for (final row in replica.values.where((r) => r.table == table)) {
        final previous = local[row.key];
        if (table == 'bookmarks') {
          final marked = previous != null && previous.deletedAt == null;
          if (marked != (row.deletedAt == null) &&
              questionIds.contains(row.id)) {
            await _db.customUpdate(
              'UPDATE practice_questions SET bookmarked = ? WHERE id = ?',
              variables: [
                Variable(row.deletedAt == null ? 1 : 0),
                Variable(row.id),
              ],
              updates: {_db.practiceQuestions},
            );
          }
          continue;
        }
        if (table == 'practice_attempts' &&
                !questionIds.contains(row.data['question_id']) ||
            table == 'mock_exams' && deferredExams.contains(row.id) ||
            table == 'mock_answers' &&
                deferredExams.contains(row.data['mock_id'])) {
          continue;
        }
        if (table == 'study_materials') {
          if (row.deletedAt != null) {
            if (previous != null) {
              await _db.customUpdate(
                'DELETE FROM study_materials WHERE id = ? AND owner_google_sub = ?',
                variables: [Variable(row.id), Variable(owner)],
                updates: {_db.studyMaterials},
                updateKind: UpdateKind.delete,
              );
            }
            continue;
          }
          if (previous == null && materialIds.contains(row.id)) continue;
        }
        final data = {
          ...row.data,
          if (table == 'goals') 'active': row.id == activeGoal ? 1 : 0,
        };
        if (previous != null &&
            (previous.deletedAt == null) == (row.deletedAt == null) &&
            jsonEncode(previous.data) == jsonEncode(data)) {
          continue;
        }
        final values = {
          'id': previous?.id ?? row.id,
          ...data,
          'updated_at': row.updatedAt ~/ 1000,
          'deleted_at': row.deletedAt == null ? null : row.deletedAt! ~/ 1000,
          'content': ?reconstructed[row.key],
        };
        final columns = values.keys.join(', ');
        final params = List.filled(values.length, '?').join(', ');
        final changes = values.keys
            .skip(1)
            .map((key) => '$key = excluded.$key')
            .join(', ');
        await _db.customInsert(
          'INSERT INTO $table ($columns) VALUES ($params) ON CONFLICT(id) DO UPDATE SET $changes',
          variables: [
            for (final value in values.values) Variable<Object>(value),
          ],
          updates: {tables[table]!},
        );
      }
    }
  }
}
