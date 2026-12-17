import 'dart:math';

import 'package:efetivei/features/questions/domain/content_selection.dart';
import 'package:efetivei/features/questions/domain/question_round.dart';
import 'package:efetivei/features/rooms/domain/draw.dart';
import 'package:efetivei/features/rooms/domain/report.dart';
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
      final history = (a.bank as MemoryBank).records;
      check(history.isEmpty, 'Histórico aguarda o fechamento');
      check(await a.answer(1, 1, false), 'Troca na questão aberta');
      check(!await b.advance(room.version), 'Somente anfitrião');
      await b.answer(1, 1, false);
      final version = room.version;
      await a.advance(version);
      await a.advance(version);
      check(room.phase == 'reveal', 'Confirmação idempotente');
      check(!await a.answer(1, 0, true), 'Troca recusada após fechar');
      check(history[1] == 1, 'Histórico guarda a resposta final');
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

Future<void> retryExam() async {
  final room = FakeRoom('exam', 'anonymous')..start();
  final client = FakeClient(room, 'b');
  final bank = MemoryBank();
  RoundController connect() =>
      RoundController(Social(client, 'b'), bank, () => room.now);
  var round = connect();
  try {
    await round.refresh();
    client.connected = false;
    round.queue(1, 0, false);
    await Future<void>.delayed(Duration.zero);
    check(
      round.offline && round.pending[1]?['choice'] == 0,
      'Falha mantém resposta',
    );
    round.queue(1, 1, true);
    check(!await round.act('submit_exam'), 'Não entrega com pendências');
    round.dispose();
    client.connected = true;
    round = connect();
    await round.refresh();
    await Future<void>.delayed(Duration.zero);
    check(
      round.pending.isEmpty &&
          room.answers['b']?['choice'] == 1 &&
          room.answers['b']?['guessed'] == true,
      'Recupera última troca ao reabrir',
    );
    round.queue(1, 0, false);
    round.queue(1, 1, false);
    await Future<void>.delayed(Duration.zero);
    check(
      round.answers.single['choice'] == 1 &&
          round.answers.single['guessed'] == false,
      'Troca rápida',
    );
    check(
      await round.act('submit_exam') && round.submitted,
      'Entrega após sincronização',
    );
    round.queue(1, 0, false);
    check(round.pending.isEmpty, 'Entrega bloqueia alterações');
  } finally {
    round.dispose();
    await room.events.close();
  }
}

void drawAndNavigate() {
  final selection = ContentSelection({
    'pt': {'Crase'},
    'mat': {'Frações'},
  });
  final result = balancedDraw<ContentKey>(
    [
      for (var i = 0; i < 4; i++) (subject: 'pt', topic: 'Crase'),
      (subject: 'pt', topic: 'Verbo'),
      (subject: 'mat', topic: 'Frações'),
      (subject: 'mat', topic: 'Soma'),
    ],
    ContentSelection.fromJson(selection.toJson()),
    (q) => q,
    Random(42),
  );
  check(
    result.take(2).map((q) => q.subject).toSet().length == 2,
    'Alterna matérias',
  );
  check(
    result.length == 5 && result.every(selection.includes),
    'Só há cinco questões dos dois assuntos',
  );
  final round = QuestionRound(
    questions: [
      for (final (i, q) in result.indexed)
        (
          id: '$i',
          subject: q.subject,
          subjectLabel: q.subject,
          topic: q.topic,
          details: <String, Object?>{},
        ),
    ],
    mode: CorrectionMode.atEnd,
    newAttemptId: () => '',
  );
  round.visit(1);
  round.current.choice = 'A';
  round.current.marked = true;
  round.visit(0);
  check(round.current.skipped && round.open.first == 0, 'Pulou e voltou');
  round.visit(1);
  check(
    round.current.marked && round.current.choice == 'A',
    'Marca preservada',
  );
}

void podiumCases() {
  final subject = <String, dynamic>{
    'subject_key': 'pt',
    'subject_name': 'Português',
    'accuracy_pct': 50,
  };
  for (final ranks in [
    [1],
    [1, 2],
    [1, 2, 3],
    [1, 1, 3],
    [1, 2, 3, 4],
  ]) {
    final ranking = <Json>[
      for (final (i, rank) in ranks.indexed)
        {
          'id': i,
          'name': 'Pessoa $i',
          'rank': rank,
          'correct': i == 0 ? 1 : 0,
          'answers': [
            {'position': 1, 'correct': i == 0, 'choice': i},
          ],
        },
    ];
    final data = <String, dynamic>{
      'ranking': ranking,
      'me': ranking.first,
      'subjects': [subject],
      'questions': [
        {'position': 1, 'subject_key': 'pt'},
      ],
    };
    final anonymous = RoomReport(data, false);
    check(anonymous.podium.single == ranking.first, 'Pódio $ranks');
    check(anonymous.celebrate, 'Confete com acerto');
    check(
      !anonymous.ahead(subject).contains('Pessoa') &&
          anonymous.highlights.isEmpty,
      'Privacidade',
    );
    if (ranks.length > 1) {
      check(
        anonymous.answer(ranking.last, anonymous.questions.single) == null,
        'Não lê resposta de outra pessoa',
      );
      check(anonymous.ahead(subject).contains('turma'), 'Comparação coletiva');
      check(
        RoomReport(data, true).ahead(subject).contains('Pessoa 1'),
        'Comparação nominal',
      );
    }
    if (ranks.where((r) => r == 1).length == 2) {
      check(RegExp('empate|dividiu').hasMatch(anonymous.message), 'Empate');
    }
    data['me'] = ranking.last;
    if (ranks.length > 1) {
      check(!anonymous.celebrate, 'Sem confete ao zerar');
      check(anonymous.podium.isEmpty, 'Sem pódio para quem zerou');
      check(anonymous.message.contains('0 acertos'), 'Incentivo ao zerar');
    }
  }
}

Future<void> main() async {
  drawAndNavigate();
  podiumCases();
  await retryExam();
  await transferPlan();
  await eventsAndRecovery();
  for (final pace in ['timed', 'host', 'exam']) {
    for (final visibility in ['open', 'anonymous']) {
      await scenario(pace, visibility);
    }
  }
}
