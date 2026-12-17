import 'dart:async';

import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/rooms/domain/round_controller.dart';

class MemoryBank implements RoundBank {
  @override
  String get id => 'room';
  @override
  final Json plan = {};
  @override
  void remember(Json values) => plan.addAll(values);
  final records = <int, int>{};
  @override
  Future<int> record(List<Json> questions, List<Json> answers) async {
    for (final a in answers) {
      if (a['choice'] != null) records[a['position']] = a['choice'];
    }
    return 0;
  }

  @override
  Future<List<Json>> batch(int size) async => [
    {'subject_key': (plan['subjects'] as List).firstOrNull ?? 'all'},
  ];
  @override
  Future<void> reserve(List<Json> batch) async {}
  @override
  Future<void> release(List<Json> batch) async {}
}

class FakeRoom {
  FakeRoom(this.pace, this.visibility);
  final String pace, visibility;
  Json? summary;
  String phase = 'lobby';
  final users = ['a', 'b', 'c'];
  final answers = <String, Json>{};
  final submitted = <String>{};
  final events = StreamController<int>.broadcast();
  int version = 1, position = 1, queued = 6;
  final added = <Json>[];
  DateTime now = DateTime.utc(2026, 12, 16);
  DateTime? deadline;
  void start() {
    phase = pace == 'exam' ? 'exam' : 'question';
    if (pace != 'host') {
      deadline = now.add(Duration(seconds: pace == 'exam' ? 1200 : 30));
    }
  }

  void advance() {
    if (phase == 'exam') {
      phase = 'done';
      return;
    }
    if (phase == 'question') {
      phase = 'reveal';
    } else {
      position++;
      phase = 'question';
      answers.clear();
    }
    if (pace == 'timed') {
      deadline = now.add(Duration(seconds: phase == 'reveal' ? 8 : 30));
    }
  }

  Json state(String user) => {
    'id': 'room',
    'host': users.first,
    'code': 'ABC234',
    'name': 'Estudo',
    'summary': summary,
    'phase': phase,
    'version': version,
    'pace': pace,
    'visibility': visibility,
    'server_now': now.toIso8601String(),
    'position': pace == 'exam' ? null : position,
    'queued_questions': queued,
    'deadline': deadline?.toIso8601String(),
    'members': [
      for (final id in users)
        {
          'id': id,
          'name': id,
          'present': true,
          'answered': answers.containsKey(id),
          'submitted': submitted.contains(id),
        },
    ],
    'questions': [
      for (var i = 0; i < (pace == 'exam' ? 5 : 1); i++)
        {
          'id': 'q$i',
          'position': position + i,
          'options': ['Sim', 'Não'],
          'statement': 'Questão',
          'subject_name': 'Português',
          'topic': 'Crase',
          if (phase == 'reveal') 'correct_choice': 0,
          if (phase == 'reveal' && visibility == 'anonymous')
            'unanswered_count': users.length - answers.length,
        },
    ],
    'my_answers': [if (answers[user] != null) answers[user]],
    if (phase == 'reveal' && visibility == 'open')
      'revealed_answers': [
        for (final id in users)
          {
            'user_id': id,
            'name': id,
            'position': position,
            'choice': answers[id]?['choice'],
          },
      ],
  };
}

class FakeClient implements SocialServer {
  FakeClient(this.room, this.user);
  final FakeRoom room;
  @override
  final String user;
  bool connected = true;
  @override
  Stream<String?> get changes => const Stream.empty();
  @override
  Stream<int> watch(String id) => room.events.stream;
  @override
  Future<Object?> request(String rpc, Json args) async {
    if (!connected) throw Exception('offline');
    final r = room;
    switch (rpc) {
      case 'my_rooms':
        return [r.state(user)];
      case 'list_friends':
        return [];
      case 'room_state':
        return r.state(user);
      case 'room_results':
        return {
          'questions': r.state(user)['questions'],
          'me': {'answers': r.state(user)['my_answers']},
        };
      case 'heartbeat':
        return {'version': r.version};
      case 'add_questions':
        final batch = rows(args['questions']);
        r.added.addAll(batch);
        r.queued += batch.length;
      case 'answer_question':
        if (r.phase != 'question' && r.phase != 'exam') {
          throw const SocialError('fase_invalida');
        }
        if (r.phase == 'question' && args['position'] != r.position) {
          throw const SocialError('questao_indisponivel');
        }
        if (r.submitted.contains(user) ||
            r.answers.containsKey(user) && r.pace == 'timed') {
          throw const SocialError('locked');
        }
        r.answers[user] = {
          'position': args['position'],
          'choice': args['choice'],
          'guessed': args['guessed'],
        };
        if (r.pace == 'timed' && r.answers.length == r.users.length) {
          r.advance();
        }
      case 'advance_room':
        if (args['expected_version'] != r.version) {
          return {'version': r.version};
        }
        if (user != r.users.first &&
            (r.deadline == null || r.now.isBefore(r.deadline!))) {
          throw const SocialError('host');
        }
        r.advance();
      case 'submit_exam':
        r.submitted.add(user);
        if (r.submitted.length == r.users.length) r.advance();
      case 'leave_room':
        r.users.remove(user);
      case 'end_room':
        r.phase = 'done';
      default:
        throw StateError(rpc);
    }
    r.events.add(++r.version);
    return {'version': r.version};
  }
}
