import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../../core/drive/drive_client.dart';
import '../../goal/data/catalog_seed.dart';
import '../../goal/domain/goal.dart';
import '../../mock/domain/mock_exam.dart';
import '../../planner/domain/plan_edits.dart';
import '../domain/sync_engine.dart';

// As colunas usam os tipos escalares do SQLite, sem payload de questão ou PDF.
const syncFields = <String, Map<String, String>>{
  'subjects': {'name': 's', 'custom': 'b', 'position': 'i'},
  'topics': {'subject_id': 's', 'name': 's', 'position': 'i'},
  'goals': {
    'source': 's',
    'catalog_exam_id': 's?',
    'area': 's?',
    'essay': 'b?',
    'duration_minutes': 'i?',
    'notice_hash': 's?',
    'exam': 's',
    'role': 's?',
    'board': 's?',
    'exam_date': 'i?',
    'no_notice': 'b',
    'active': 'b',
  },
  'goal_subjects': {'goal_id': 's', 'subject_id': 's', 'level': 's'},
  'bookmarks': <String, String>{},
  'practice_attempts': {
    'question_id': 's',
    'selected': 's',
    'expected': 's',
    'mode': 's',
    'answered_millis': 'i',
    'guessed': 'b',
  },
  'mock_exams': {
    'kind': 's',
    'title': 's',
    'goal_id': 's?',
    'source_id': 's?',
    'plan_block': 's?',
    'limit_seconds': 'i',
    'elapsed_seconds': 'i',
    'finished_millis': 'i?',
    'payload': 's',
  },
  'mock_answers': {
    'mock_id': 's',
    'position': 'i',
    'question_id': 's?',
    'subject_key': 's',
    'block': 'i',
    'expected': 's?',
    'selected': 's?',
    'guessed': 'b',
    'seconds': 'i',
  },
  'preferences': {'name': 's', 'value': 's'},
  'study_materials': {
    'title': 's',
    'size': 'i',
    'drive_id': 's',
    'owner_google_sub': 's',
    'link_managed': 'b',
  },
};

final seedSubjects = {for (final (id, _, _) in catalogSeed) id};
final seedTopics = {
  for (final (id, _, items) in catalogSeed)
    for (final name in items) (id, name),
};

final _planKey = RegExp(r'^planner\.v1\.[a-f0-9]{64}$');
bool syncedPreference(String name) =>
    const {
      'theme',
      'appearance',
      'study',
      'avatar',
      'onboarding',
    }.contains(name) ||
    _planKey.hasMatch(name);

void validateProjection(SyncRecord row, String owner) {
  final data = row.data;
  final fields = syncFields[row.table];
  if (fields == null ||
      data.length != fields.length + 1 ||
      data['created_at'] is! int ||
      (row.table != 'subjects' && !Uuid.isValidUUID(fromString: row.id))) {
    throw const FormatException();
  }
  for (final MapEntry(key: name, value: type) in fields.entries) {
    final value = data[name];
    if (!data.containsKey(name) ||
        !(switch (type[0]) {
          _ when value == null => type.endsWith('?'),
          's' => value is String,
          'i' => value is int && value.abs() <= 8640000000000000,
          'b' => value is int && (value == 0 || value == 1),
          _ => false,
        })) {
      throw const FormatException();
    }
  }
  if (row.table == 'study_materials' &&
      (data['owner_google_sub'] != owner ||
          !DriveClient.fileIdPattern.hasMatch(data['drive_id']! as String) ||
          (data['size']! as int) < 0)) {
    throw const FormatException();
  }
  if (row.table == 'subjects' && seedSubjects.contains(row.id) ||
      row.table == 'topics' &&
          seedTopics.contains((data['subject_id'], data['name']))) {
    throw const FormatException();
  }
  try {
    switch (row.table) {
      case 'goals':
        GoalOrigin.values.byName(data['source']! as String);
      case 'mock_exams':
        MockKind.values.byName(data['kind']! as String);
        final payload = jsonDecode(data['payload']! as String) as Map;
        (payload['notices'] as List).cast<String>().toList();
        for (final block in payload['blocks'] as List) {
          MockBlock.fromJson(block as Map<String, Object?>);
        }
      case 'preferences':
        final name = data['name']! as String;
        final value = data['value']! as String;
        if (!syncedPreference(name)) throw const FormatException();
        if (name == 'study') jsonDecode(value) as Map<String, Object?>;
        if (name == 'avatar' && value != 'none') base64Decode(value);
        if (_planKey.hasMatch(name)) {
          final plan = jsonDecode(value) as Map;
          if (plan['revision'] is! int) throw const FormatException();
          for (final window in plan['windows'] as List) {
            SavedPlan.fromJson(window as Map<String, Object?>);
          }
        }
    }
  } on TypeError {
    throw const FormatException();
  } on ArgumentError {
    throw const FormatException();
  } on StateError {
    throw const FormatException();
  }
}
