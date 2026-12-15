import 'dart:io';
import 'dart:math';

import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/planner/domain/study_regime.dart';
import 'package:flutter_test/flutter_test.dart';

import 'personas.dart';

/// Alunos nos extremos: muito ou quase nenhum tempo, prova amanhã ou daqui a
/// meses, uma ou vinte matérias, com resultados muito bons ou muito ruins.
Persona _extreme(int seed) {
  final random = Random(seed);
  T pick<T>(List<T> values) => values[random.nextInt(values.length)];
  final count = pick([1, 2, 3, 5, 8, 12, 15, 20]);
  final weights = [
    for (var i = 0; i < count; i++) pick([1, 1, 2, 5, 20]),
  ];
  final total = weights.fold(0, (a, b) => a + b);
  final start = DateTime.utc(2026, 12, 14).add(Duration(days: seed % 7));
  final days = pick([null, 1, 2, 3, 5, 7, 10, 11, 14, 21, 35, 60, 90]);
  final base = pick([10, 20, 30, 45, 60, 90, 120, 240, 360, 600]);
  final topics = pick([1, 3, 8, 20]);
  final known = random.nextInt(5) > 0;
  return Persona(
    name: 'extremo $seed',
    start: start,
    exam: days == null ? null : start.add(Duration(days: days)),
    minutes: [
      for (var d = 0; d < 7; d++) pick([base, base, base, 0, 240]),
    ],
    weeks: days == null ? 4 : ((days + 6) ~/ 7).clamp(1, 13),
    essay: random.nextBool(),
    essayShare: .2,
    themes: [
      for (var i = 1; i <= pick([1, 2, 8]); i++) 'Tema $i',
    ],
    mockDuration: pick([null, 60, 180, 300]),
    results: random.nextInt(4) > 0,
    adaptive: random.nextBool(),
    skill: {
      for (var i = 0; i < count; i++) 's$i': pick([0.0, .2, .5, .8, 1.0]),
    },
    pauses: [
      if (random.nextInt(3) == 0)
        for (var i = 0; i < 4; i++) start.add(Duration(days: 2 + i)),
    ],
    subjects: {
      for (var i = 0; i < count; i++)
        's$i': (
          name: 's$i',
          level: pick(SubjectLevel.values),
          topics: [for (var t = 1; t <= topics; t++) 's$i tema $t'],
          share: known ? weights[i] / total : null,
          minimum: random.nextInt(3) == 0 ? 5 : null,
          ratio: null,
        ),
    },
  );
}

/// O que não pode acontecer com aluno nenhum.
List<String> _problems(Run plan) {
  final found = <String>[];
  final persona = plan.persona, exam = persona.exam;
  void add(DateTime date, String text) => found.add('${dayLabel(date)} $text');
  for (final v in auditRun(plan).violations) {
    add(v.date, '${v.rule.name} ${v.detail}');
  }

  final required = [
    for (final b in plan.blocks)
      if (!(b.reason?.startsWith(optionalPrefix) ?? false)) b,
  ];
  var useful = 0, long = 0;
  for (final day in plan.weeks.expand((week) => week.days)) {
    // A sugestão opcional cai de propósito no dia de folga.
    final used = sumMinutes(
      day.blocks.where((b) => !(b.reason?.startsWith(optionalPrefix) ?? false)),
    );
    if (used > day.availableMinutes) add(day.date, 'passa do tempo do dia');
    if (exam != null && !day.date.isBefore(exam)) {
      if (day.blocks.isNotEmpty) add(day.date, 'estudo na prova ou depois');
      continue;
    }
    if (persona.pauses.contains(day.date)) {
      if (day.blocks.isNotEmpty) add(day.date, 'estudo em pausa');
      continue;
    }
    final room = dayCapacity(
      day.date,
      day.availableMinutes,
      exam?.difference(day.date).inDays,
    );
    if (room >= minEssayBlock) {
      useful += room;
      // Longe da véspera, um dia em que a redação cabe.
      if ((exam?.difference(day.date).inDays ?? 99) > 2) long++;
    }
    if (room >= 20 && used == 0) add(day.date, 'dia livre com $room min');
  }

  // Redação: escrever, corrigir uma vez e só então reescrever.
  final essays = required.where((b) => b.activity == StudyActivity.essay);
  final steps = {
    for (final kind in [StudyActivity.grading, StudyActivity.rewrite])
      kind: required.where((b) => b.activity == kind).toList(),
  };
  for (final MapEntry(key: kind, value: done) in steps.entries) {
    if (done.length > essays.length) {
      add(done.last.date, '${kind.name} repetida');
    }
    for (final (i, block) in done.indexed) {
      final before = essays.where((e) => !e.date.isAfter(block.date)).length;
      if (before < i + 1) add(block.date, '${kind.name} antes da redação');
    }
  }

  // Cada simulado tem uma correção só, no tamanho dele.
  final corrected = sumMinutes(
    required.where(
      (b) =>
          b.subjectKey == wholeExamKey &&
          b.activity == StudyActivity.review &&
          b.topic == null,
    ),
  );
  final mocks = required.where((b) => b.activity == StudyActivity.mockExam);
  final limit = mocks.fold<num>(
    0,
    (sum, m) => sum + max(minCorrectionBlock, m.minutes * .6) + 10,
  );
  if (corrected > limit) {
    found.add('correção de simulado: $corrected min para ${sumMinutes(mocks)}');
  }

  if (persona.strategy.schedule == ScheduleMode.cycle) {
    final days = exam?.difference(persona.start).inDays ?? 28;
    final seen = {for (final b in required) b.subjectKey};
    final count = persona.subjects.length;
    // Há casos impossíveis: pode ficar coisa de fora, desde que o plano avise.
    final warned = {
      for (final day in plan.weeks.expand((week) => week.days))
        for (final issue in day.issues) (issue.kind, issue.activity),
    };
    final tight = warned.any((w) => w.$1 == CalendarIssueKind.contentDeficit);
    if (days >= 21 && useful >= 90 * count + 900 && !tight) {
      for (final key in persona.subjects.keys) {
        if (!seen.contains(key)) found.add('$key nunca aparece ($useful min)');
      }
    }
    if (persona.essay &&
        days >= 5 &&
        long >= 4 &&
        essays.isEmpty &&
        !warned.contains((
          CalendarIssueKind.insufficientTime,
          StudyActivity.essay,
        ))) {
      found.add('sem redação com $useful min');
    }
  }
  return found;
}

void main() {
  // Para uma busca maior: PIORES=3000 INICIO=5000 flutter test <este arquivo>
  int setting(String name, int fallback) =>
      int.parse(Platform.environment[name] ?? '$fallback');
  final first = setting('INICIO', 0), count = setting('PIORES', 150);

  test('piores casos: nenhum aluno extremo recebe um plano quebrado', () {
    final failures = <String>[];
    for (var seed = first; seed < first + count; seed++) {
      final persona = _extreme(seed);
      try {
        final problems = _problems(run(persona));
        failures.addAll(problems.take(2).map((p) => '${persona.name}: $p'));
      } catch (error, stack) {
        failures.add(
          '${persona.name}: $error '
          '${stack.toString().split('\n').take(4).join(' | ')}',
        );
      }
    }
    expect(
      failures,
      isEmpty,
      reason: '${failures.length}\n${failures.take(40).join('\n')}',
    );
  }, timeout: const Timeout(Duration(minutes: 9)));

  test('a mesma entrada gera sempre o mesmo plano', () {
    String text(Run plan) => [
      for (final b in plan.blocks)
        '${b.date} ${b.startMinute} ${b.minutes} ${b.subjectKey} '
            '${b.activity.name} ${b.topic} ${b.reason}',
    ].join('\n');
    for (var seed = 0; seed < 15; seed++) {
      expect(text(run(_extreme(seed))), text(run(_extreme(seed))));
    }
  });
}
