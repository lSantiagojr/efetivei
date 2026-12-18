import 'package:efetivei/features/rooms/domain/report.dart';

import 'dart:async';
import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/rooms/domain/round_controller.dart';
import 'package:efetivei/features/rooms/ui/create_screen.dart' show whenLabel;
import 'package:efetivei/features/rooms/ui/round_screen.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/study_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_room.dart';

class _Client extends FakeClient {
  _Client(super.room, super.user);
  final calls = <String>[];
  Json? essay;
  bool? rejectBatch;
  VoidCallback? onBatch;

  @override
  Future<Object?> request(String rpc, Json args) async {
    calls.add(rpc);
    switch (rpc) {
      case 'room_results':
        return {'me': null, 'questions': []};
      case 'room_state':
        return {...room.state(user), 'essay': essay};
      case 'start_room':
        onBatch?.call();
        if (rejectBatch == true) return {'message': 'sala_indisponivel'};
        if (rejectBatch == false) {
          room.added.addAll(rows(args['questions']));
          return Completer<Object?>().future;
        }
        return {'version': 2};
      default:
        return super.request(rpc, args);
    }
  }
}

class _Bank extends MemoryBank {
  final used = <String>{};
  @override
  Future<List<Json>> batch(int size) async => [
    for (final id in ['q1', 'q2'])
      if (!used.contains(id)) {'id': id},
  ].take(size).toList();

  @override
  Future<void> reserve(List<Json> batch) async =>
      used.addAll(batch.map((q) => q['id'] as String));
  @override
  Future<void> release(List<Json> batch) async =>
      used.removeAll(batch.map((q) => q['id'] as String));
}

void main() {
  testWidgets('redação antecipada mantém o prazo e o início ao reabrir', (
    tester,
  ) async {
    final room = FakeRoom('host', 'open');
    addTearDown(room.events.close);
    final deadline = room.now.add(const Duration(days: 3));
    final client = _Client(room, 'b')
      ..essay = {
        'mode': 'early',
        'theme': 'Os desafios do acesso à justiça digital no Brasil',
        'minutes': 30,
        'started_at': room.now.toIso8601String(),
        'ends_at': room.now.add(const Duration(minutes: 30)).toIso8601String(),
        'deadline': deadline.toIso8601String(),
      };
    room.now = room.now.add(const Duration(days: 1));
    final registry = ActionRegistry();
    String? saved;
    registry.register(
      AppAction<String, bool>(
        name: 'study.select',
        validate: (_) => [],
        execute: (value) async {
          saved = value;
          return const ActionSuccess(true);
        },
      ),
    );
    final first = Session(registry, () => room.now, Random(1), () {});
    final second = Session(registry, () => room.now, Random(1), () {});
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    Future<void> show(Session session) async {
      await tester.pumpWidget(
        StudyScope(
          session: session,
          child: MaterialApp(
            home: RoundScreen(Social(client, 'b'), session, 'room'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(first);
    expect(find.text('Até ${whenLabel(deadline.toLocal())}'), findsOneWidget);
    await tester.tap(find.text('Abrir redação'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iniciar'));
    await tester.pumpAndSettle();
    expect(saved, contains(room.now.toIso8601String()));
    await tester.pumpWidget(const SizedBox());
    room.now = room.now.add(const Duration(minutes: 10));
    second.restore(null, saved, null);
    await show(second);
    await tester.tap(find.text('Abrir redação'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar redação?'), findsNothing);
    expect(find.textContaining('20:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sala cancelada apresenta resultado sem registrar respostas', (
    tester,
  ) async {
    final room = FakeRoom('host', 'open')..phase = 'done';
    final session = Session(ActionRegistry(), () => room.now, Random(1), () {});
    addTearDown(room.events.close);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: RoundScreen(Social(_Client(room, 'b'), 'b'), session, 'room'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sala cancelada'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final rejected in [false, true]) {
    testWidgets('reserva lote antes do envio, recusa confirmada: $rejected', (
      tester,
    ) async {
      final room = FakeRoom('host', 'open');
      final client = _Client(room, 'a')..rejectBatch = rejected;
      final bank = _Bank()..remember({'subjects': []});
      Set<String>? reserved;
      client.onBatch = () => reserved = {...bank.used};
      final round = RoundController(Social(client, 'a'), bank, () => room.now);
      addTearDown(room.events.close);
      addTearDown(round.dispose);
      await round.refresh();
      final sending = round.supply(1);
      await tester.pump();
      if (!rejected) {
        expect(room.added.single['id'], 'q1');
        await tester.pump(const Duration(seconds: 10));
      }
      await sending;
      expect(reserved, {'q1'});
      expect((await bank.batch(1)).single['id'], rejected ? 'q1' : 'q2');
    });
  }

  test('reveal sem fila consulta o estado a cada cinco segundos', () async {
    final room = FakeRoom('timed', 'open')
      ..start()
      ..advance()
      ..position = 200
      ..queued = 0;
    room.now = room.deadline!;
    final client = _Client(room, 'b');
    final round = RoundController(
      Social(client, 'b'),
      MemoryBank(),
      () => room.now,
    );
    addTearDown(room.events.close);
    addTearDown(round.dispose);
    await round.refresh();
    for (var i = 0; i < 5; i++) {
      await round.tick();
    }
    expect(client.calls, ['room_state', 'room_state']);
  });
  test('uma matéria só não vira melhor e pior ao mesmo tempo', () {
    final me = <String, dynamic>{
      'id': 'eu',
      'rank': 1,
      'correct': 1,
      'answers': [
        {'position': 1, 'correct': true, 'choice': 0},
        {'position': 2, 'correct': false, 'choice': 1},
      ],
    };
    final report = RoomReport({
      'ranking': [me],
      'me': me,
      'subjects': [
        {'subject_key': 'pt', 'subject_name': 'Português'},
      ],
      'questions': [
        {'position': 1, 'subject_key': 'pt'},
        {'position': 2, 'subject_key': 'pt'},
      ],
    }, true);
    expect(report.scores.single['subject_key'], 'pt');
    expect(report.weak, isNull);
  });
}
