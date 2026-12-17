import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:uuid/uuid.dart';

import '../../../core/actions/actions.dart';
import '../../friends/domain/social.dart';
import '../../questions/data/practice_store.dart';
import '../../questions/domain/practice_queue.dart';
import '../../study/domain/session.dart';
import 'round_controller.dart';
import '../../questions/domain/content_selection.dart';
import 'draw.dart';

class RoomBank implements RoundBank {
  RoomBank(this.session, this.user, this.id);
  final Session session;
  final String user;
  @override
  final String id;
  PracticeQueue? _queue;
  String get key => 'room.$user.$id';
  @override
  Json get plan {
    final raw = session.text(key);
    return raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw);
  }

  @override
  void remember(Json values) => session.update({
    key: jsonEncode({...plan, ...values}),
  });
  Future<PracticeQueue> load() async {
    if (_queue != null) return _queue!;
    final result = await session.registry.run('practice.open', true);
    if (result case ActionSuccess(:final PracticeSnapshot value)) {
      return _queue = PracticeQueue(value, 'practice', const []);
    }
    throw const SocialError('Não foi possível abrir o banco de questões.');
  }

  @override
  Future<List<Json>> batch(int size) async {
    final bank = await load(), config = plan;
    final subjects = List<String>.from(config['subjects'] ?? []);
    final used = Set<String>.from(config['used'] ?? []);
    final ids = List<String>.from(config['draw'] ?? []);
    final pool = ids.isNotEmpty
        ? [
            for (final id in ids)
              if (!used.contains(id) && bank.snapshot.byId[id] != null)
                bank.snapshot.byId[id]!,
          ]
        : balancedDraw(
            bank.rows.where((q) => !used.contains(q.id)),
            subjects.isEmpty
                ? ContentSelection.all(bank.subjects.keys)
                : ContentSelection.all(subjects),
            (q) => (subject: q.subjectKey, topic: q.topic),
            session.random,
          );
    return encodeBatch(bank, pool.map((q) => q.id), size);
  }

  static List<Json> encodeBatch(
    PracticeQueue bank,
    Iterable<String> ids,
    int size,
  ) {
    final result = <Json>[];
    var bytes = 2;
    for (final id in ids) {
      final q = bank.snapshot.byId[id]!;
      final d = bank.details(q), options = d['options'] as Map;
      final item = <String, dynamic>{
        'id': q.id,
        'subject_key': q.subjectKey,
        'subject_name': q.subjectLabel,
        'topic': q.topic,
        'statement': d['prompt'],
        'text': d['passage'],
        'figure': d['figure'],
        'options': options.values.toList(),
        'correct_choice': options.keys.toList().indexOf(d['answer']),
      };
      final length = utf8.encode(jsonEncode(item)).length + 1;
      if (bytes + length > 395000) continue;
      bytes += length;
      result.add(item);
      if (result.length >= size) break;
    }
    return result;
  }

  @override
  Future<void> reserve(List<Json> batch) async {
    remember({
      'used': {
        ...?plan['used'] as List?,
        for (final q in batch) q['id'],
      }.toList(),
    });
    await session.saved;
  }

  @override
  Future<void> release(List<Json> batch) async {
    final ids = {for (final q in batch) q['id']};
    remember({
      'used': [
        for (final id in plan['used'] as List? ?? [])
          if (!ids.contains(id)) id,
      ],
    });
    await session.saved;
  }

  DateTime? get essayStart => DateTime.tryParse(plan['essay_started'] ?? '');

  Future<DateTime> beginEssay(DateTime now) async {
    if (essayStart case final DateTime started) return started;
    remember({'essay_started': now.toUtc().toIso8601String()});
    await session.saved;
    return now;
  }

  @override
  Future<int> record(List<Json> questions, List<Json> answers) async {
    if (answers.every((a) => a['choice'] == null)) return 0;
    final bank = await load();
    var missing = 0;
    for (final a in answers) {
      if (a['choice'] == null) continue;
      final pos = a['position'];
      final q = questions.where((q) => q['position'] == pos).firstOrNull;
      if (q == null) continue;
      final local = bank.snapshot.byId[q['id']];
      if (local == null) {
        missing++;
        continue;
      }
      final options = bank.details(local)['options'] as Map;
      final index = a['choice'] as int;
      if (index < 0 ||
          index >= options.length ||
          !listEquals(options.values.toList(), q['options'] as List) ||
          bank.details(local)['prompt'] != q['statement'] ||
          (q['correct_choice'] != null &&
              options.keys.toList().indexOf(bank.details(local)['answer']) !=
                  q['correct_choice'])) {
        missing++;
        continue;
      }
      final PracticeSubmission input = (
        id: const Uuid().v5(
          Namespace.url.value,
          'efetivei/sala/$user/$id/$pos',
        ),
        questionId: local.id,
        choice: options.keys.elementAt(index) as String,
        mode: 'sala',
      );
      final action = a['guessed'] == true
          ? 'practice.room_guess'
          : 'practice.answer';
      if (await session.registry.run(action, input) is ActionFailure) {
        missing++;
      }
    }
    return missing;
  }
}
