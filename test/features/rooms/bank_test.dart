import 'dart:convert';
import 'dart:math';

import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/rooms/domain/round_controller.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/rooms/domain/room_bank.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_room.dart';

class _Results extends FakeClient {
  _Results(super.room, super.user);
  @override
  Future<Object?> request(String rpc, Json args) async {
    if (rpc != 'room_results') return super.request(rpc, args);
    final result = await super.request(rpc, args) as Json;
    result['me']['answers'].add(<String, dynamic>{
      'position': 2,
      'choice': null,
      'guessed': null,
    });
    return result;
  }
}

void main() {
  test(
    'Resultado envia só a alternativa marcada, com chute, ao histórico',
    () async {
      final room = FakeRoom('exam', 'anonymous')..start();
      addTearDown(room.events.close);
      final api = Social(_Results(room, 'b'), 'b');
      final registry = ActionRegistry();
      final session = Session(registry, () => room.now, Random(1), () {});
      addTearDown(session.dispose);
      final snapshot = PracticeSnapshot([
        for (final q in rows(room.state('b')['questions']))
          PracticeQuestion(
            id: q['id'],
            createdAt: room.now,
            updatedAt: room.now,
            subjectKey: 'pt',
            subjectLabel: 'Português',
            topic: 'Crase',
            bookmarked: false,
            payload: jsonEncode({
              'prompt': q['statement'],
              'options': {'A': 'Sim', 'B': 'Não'},
              'answer': 'A',
            }),
          ),
      ], const []);
      registry.register(
        AppAction<bool, PracticeSnapshot>(
          name: 'practice.open',
          validate: (_) => const [],
          execute: (_) async => ActionSuccess(snapshot),
        ),
      );
      final writes = <(String, PracticeSubmission)>[];
      for (final name in ['practice.room_guess', 'practice.answer']) {
        registry.register(
          AppAction<PracticeSubmission, bool>(
            name: name,
            validate: (_) => const [],
            execute: (value) async {
              writes.add((name, value));
              return const ActionSuccess(true);
            },
          ),
        );
      }
      final round = RoundController(
        api,
        RoomBank(session, 'b', 'room'),
        () => room.now,
      );
      addTearDown(round.dispose);
      await round.refresh();
      await round.answer(1, 0, true);
      expect(writes, isEmpty);
      await Social(
        FakeClient(room, 'a'),
        'a',
      ).send('end_room', {'room': 'room'});
      await round.refresh();
      expect(rows(round.result!['me']['answers']), hasLength(2));
      expect(writes.single.$1, 'practice.room_guess');
      expect(writes.single.$2.mode, 'sala');
      expect(writes.single.$2.choice, 'A');
      expect(writes.single.$2.questionId, 'q0');
    },
  );
  test('Lote, filtro e ID estável após reabrir a sala', () async {
    final clock = DateTime.utc(2026, 12, 16);
    final registry = ActionRegistry();
    final session = Session(registry, () => clock, Random(2), () {});
    addTearDown(session.dispose);
    registry.register(
      AppAction<String, String>(
        name: 'study.select',
        validate: (_) => const [],
        execute: (value) async => ActionSuccess(value),
      ),
    );
    final snapshot = PracticeSnapshot([
      for (var i = 0; i < 4; i++)
        PracticeQuestion(
          id: 'q$i',
          createdAt: clock,
          updatedAt: clock,
          subjectKey: i == 0 ? 'math' : 'pt',
          subjectLabel: 'Disciplina',
          topic: 'Tema',
          bookmarked: false,
          payload: jsonEncode({
            'prompt': 'Texto $i',
            'options': {'C': 'Certo', 'E': 'Errado'},
            'answer': 'E',
          }),
        ),
    ], const []);
    registry.register(
      AppAction<bool, PracticeSnapshot>(
        name: 'practice.open',
        validate: (_) => const [],
        execute: (_) async => ActionSuccess(snapshot),
      ),
    );
    final attempts = <PracticeSubmission>[];
    registry.register(
      AppAction<PracticeSubmission, bool>(
        name: 'practice.answer',
        validate: (_) => const [],
        execute: (value) async {
          attempts.add(value);
          return const ActionSuccess(false);
        },
      ),
    );
    final bank = RoomBank(session, 'user', 'room')
      ..remember({
        'subjects': ['pt'],
      });
    final batch = await bank.batch(2);
    expect(batch.length, 2);
    expect(batch.first['correct_choice'], 1);
    expect(batch.first['options'], ['Certo', 'Errado']);
    await bank.reserve(batch);
    await session.saved;
    final restored = RoomBank(session, 'user', 'room');
    final next = await restored.batch(12);
    expect(next.single['subject_key'], 'pt');
    expect(batch.map((q) => q['id']), isNot(contains(next.single['id'])));
    final questions = [
      {...batch.first, 'position': 1},
    ];
    final answers = [
      {'position': 1, 'choice': 0},
      {'position': 2, 'choice': null},
    ];
    await bank.record(questions, answers);
    await restored.record(questions, answers);
    expect(attempts.length, 2);
    expect(attempts.first, attempts.last);
    expect(attempts.first.choice, 'C');
    expect(attempts.first.mode, 'sala');
  });
}
