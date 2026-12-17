import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/rooms/domain/round_controller.dart';

import 'contract_check.dart' show check;
import 'fake_room.dart';

Future<void> scenario(String pace, String visibility) async {
  final room = FakeRoom(pace, visibility)..start();
  final clients = [for (final user in room.users) FakeClient(room, user)];
  final controllers = [
    for (final client in clients)
      RoundController(
        Social(client, client.user),
        MemoryBank(),
        () => room.now.add(const Duration(days: 2)),
      ),
  ];
  final [a, b, c] = controllers;
  Future<void> sync() => Future.wait(controllers.map((x) => x.refresh()));
  try {
    await sync();
    check(a.host && !b.host && a.open == (visibility == 'open'), 'Entrada');
    check(
      a.left ==
          switch (pace) {
            'timed' => 30,
            'exam' => 1200,
            _ => null,
          },
      'Relógio',
    );
    check(await a.answer(1, 0, true), 'Primeira resposta');
    await sync();
    check(
      b.answers.isEmpty &&
          b.people.first['answered'] == true &&
          !b.state!.containsKey('revealed_answers'),
      'Privacidade',
    );
    clients.last.connected = false;
    await c.refresh();
    check(c.offline, 'Queda');
    if (pace == 'exam') {
      check(await a.answer(1, 1, false), 'Troca');
      check(a.answers.single['choice'] == 1, 'Troca confirmada');
      await a.act('submit_exam');
      await b.act('submit_exam');
      check(a.submitted && a.result == null, 'Sem correção antecipada');
    } else if (pace == 'host') {
      check(!await b.advance(room.version), 'Somente anfitrião');
      await b.answer(1, 1, false);
      final version = room.version;
      await a.advance(version);
      await a.advance(version);
      check(room.phase == 'reveal', 'Confirmação idempotente');
    } else {
      room.now = room.deadline!;
      await b.refresh();
      check(room.phase == 'reveal', 'Fim do prazo');
    }
    clients.last.connected = true;
    await c.refresh();
    check(!c.offline && c.state!['phase'] == room.phase, 'Reconexão');
    if (pace == 'exam') {
      await c.act('submit_exam');
      await sync();
      check(
        a.result != null && (a.bank as MemoryBank).records[1] == 1,
        'Entrega final',
      );
    } else {
      await sync();
      check((a.bank as MemoryBank).records.length == 1, 'Registro único');
      check(
        c.open
            ? rows(c.state!['revealed_answers']).last['choice'] == null
            : c.questions.single['unanswered_count'] > 0 &&
                  !c.state!.containsKey('revealed_answers'),
        'Em branco',
      );
      await a.act('leave_room');
      await b.refresh();
      check(b.host, 'Transferência');
      if (pace == 'timed') {
        room.now = room.deadline!;
        await c.refresh();
      } else {
        await b.advance(room.version);
      }
      await c.refresh();
      check(c.state!['position'] == 2, 'Segunda questão');
      await c.act('end_room');
      check(c.result != null, 'Encerramento por membro');
    }
  } finally {
    for (final x in controllers) {
      x.dispose();
    }
    await room.events.close();
  }
}

Future<void> eventsAndRecovery() async {
  final room = FakeRoom('timed', 'open')..start();
  final clients = [for (final id in room.users) FakeClient(room, id)];
  final group = [
    for (final client in clients)
      RoundController(Social(client, client.user), MemoryBank(), () => room.now)
        ..start(),
  ];
  final [a, b, c] = group;
  try {
    await Future<void>.delayed(Duration.zero);
    await a.answer(1, 0, false);
    await Future<void>.delayed(Duration.zero);
    check(b.people.first['answered'] == true, 'Broadcast');
    clients.last.connected = false;
    await b.answer(1, 1, true);
    await Future<void>.delayed(Duration.zero);
    check(c.offline, 'Aviso sem rede');
    clients.last.connected = true;
    for (var i = 0; i < 5; i++) {
      await c.tick();
    }
    check(!c.offline && c.people[1]['answered'] == true, 'Recuperação em 5 s');
    await c.answer(1, 0, false);
    await Future<void>.delayed(Duration.zero);
    check(
      a.state!['phase'] == 'reveal' && a.left == 8,
      'Todos presentes responderam',
    );
  } finally {
    for (final x in group) {
      x.dispose();
    }
    await room.events.close();
  }
}

Future<void> transferPlan() async {
  final room = FakeRoom('timed', 'open')
    ..queued = 3
    ..start();
  final successor = RoundController(
    Social(FakeClient(room, 'b'), 'b'),
    MemoryBank(),
    () => room.now,
  );
  try {
    await successor.refresh();
    check(!successor.needsPlan, 'Participante não configura a sala');
    await Social(
      FakeClient(room, 'a'),
      'a',
    ).send('leave_room', {'room': 'room'});
    await successor.refresh();
    check(
      successor.needsPlan && room.added.isEmpty,
      'Aguardar matérias após transferência',
    );
    room.now = room.deadline!;
    await successor.refresh();
    check(
      room.phase == 'reveal' && room.added.isEmpty,
      'Relógio continua sem configuração',
    );
    await successor.configure(['pt']);
    check(
      !successor.needsPlan && room.added.single['subject_key'] == 'pt',
      'Reposição após escolha',
    );
  } finally {
    successor.dispose();
    await room.events.close();
  }
}

Future<void> main() async {
  await transferPlan();
  await eventsAndRecovery();
  for (final pace in ['timed', 'host', 'exam']) {
    for (final visibility in ['open', 'anonymous']) {
      await scenario(pace, visibility);
    }
  }
}
