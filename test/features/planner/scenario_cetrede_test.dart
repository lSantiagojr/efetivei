// Regressão com um aluno real: Psicopedagogo, Prefeitura de Boa Viagem (CE),
// CETREDE, prova em 17/01/2027. Cinco semanas seguidas, como no app, e o
// mesmo aluno começando a sete dias da prova.
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_regime.dart';
import 'package:flutter_test/flutter_test.dart';

import 'personas.dart';

final _exam = cetredeExam;
final _examDate = cetredeExamDate;
const _levels = cetredeLevels;

int _daysToExam(DateTime date) => _examDate.difference(date).inDays;

bool _studies(StudyCalendarBlock b) =>
    b.subjectKey != wholeExamKey &&
    (b.activity == StudyActivity.theory ||
        b.activity == StudyActivity.questions);

bool _optional(StudyCalendarBlock b) => b.reason!.startsWith(optionalPrefix);

Map<String?, List<DateTime>> _contacts(
  Iterable<StudyCalendarBlock> blocks,
  String subject,
) {
  final result = <String?, List<DateTime>>{};
  for (final b in blocks) {
    if (b.subjectKey != subject || _optional(b)) continue;
    final dates = result[b.topic] ??= [];
    if (!dates.contains(b.date)) dates.add(b.date);
  }
  return result;
}

void main() {
  late final Run long, week;
  late final List<StudyCalendarDay> days, weekDays;
  late final List<StudyCalendarBlock> blocks;

  setUpAll(() {
    long = run(cetrede(diagnosed: true));
    week = run(
      cetrede(start: DateTime.utc(2027, 1, 10), weeks: 1, diagnosed: true),
    );
    days = [for (final w in long.weeks) ...w.days];
    weekDays = [for (final w in week.weeks) ...w.days];
    blocks = long.blocks;
    writePlan('build/cenario_cetrede.md', 'Cenário CETREDE', long);
    writePlan(
      'build/cenario_cetrede_7dias.md',
      'Cenário CETREDE a 7 dias',
      week,
    );
  });

  test('o peso na nota vem dos blocos do edital', () {
    final grade = _exam.gradeShares;
    expect(grade.subjects['psico'], closeTo(.6, 1e-9));
    expect(grade.subjects['pt'], closeTo(.04, 1e-9));
    expect(grade.essay, closeTo(.2, 1e-9));
    expect(grade.estimated, {'pt', 'mat', 'atu', 'edu', 'did'});
  });

  test('R13: a checagem final passa nos dois prazos, sem violação', () {
    for (final plan in [long, week]) {
      final audit = auditRun(plan);
      expect(audit.violations, isEmpty, reason: plan.persona.name);
      expect(
        audit.gaps.map((g) => g.message),
        isEmpty,
        reason: plan.persona.name,
      );
    }
  });

  test('R1: a matéria que decide recebe de 40% a 50% e ninguém some', () {
    final study = blocks.where((b) => b.subjectKey != wholeExamKey).toList();
    double share(String key) =>
        sumMinutes(study.where((b) => b.subjectKey == key)) / sumMinutes(study);
    expect(share('psico'), inInclusiveRange(.4, .52));
    for (final key in _levels.keys) {
      expect(share(key), greaterThanOrEqualTo(.03), reason: key);
    }
  });

  test('R1: o motivo não afirma peso por matéria quando é estimado', () {
    for (final b in blocks.where(
      (b) => b.subjectKey != wholeExamKey && b.subjectKey != 'psico',
    )) {
      expect(b.reason, isNot(contains('% da sua nota')), reason: b.subjectKey);
    }
    expect(
      blocks.where((b) => b.subjectKey == 'did').map((b) => b.reason).join(),
      contains('40 questões, 20% da nota); nº por matéria estimado'),
    );
  });

  test('R2: todo tópico da matéria pesada tem dois contatos', () {
    final contacts = _contacts(blocks, 'psico');
    for (final topic in cetredeTopics['psico']!) {
      expect(
        contacts[topic]?.length ?? 0,
        greaterThanOrEqualTo(2),
        reason: topic,
      );
    }
  });

  test('R3: a primeira retomada é curta e os prioritários voltam no fim', () {
    var opened = 0, soon = 0;
    for (final key in _levels.keys) {
      for (final dates in _contacts(blocks, key).values) {
        if (_daysToExam(dates.first) <= 3) continue;
        opened++;
        if (dates.length > 1 && dates[1].difference(dates[0]).inDays <= 3) {
          soon++;
        }
      }
    }
    expect(soon / opened, greaterThanOrEqualTo(.8));
    final contacts = _contacts(blocks, 'psico');
    for (final topic in [psicoAssessment, psicoDisorders, psicoIntervention]) {
      expect(
        _daysToExam(contacts[topic]!.last),
        lessThanOrEqualTo(3),
        reason: topic,
      );
    }
  });

  test('R4: cada tipo de matéria tem o seu método', () {
    Iterable<StudyCalendarBlock> of(String key, [StudyActivity? activity]) =>
        blocks.where(
          (b) =>
              b.subjectKey == key &&
              (activity == null || b.activity == activity),
        );
    expect(
      of('mat', StudyActivity.theory).map((b) => b.reason),
      everyElement(startsWith('Exemplo resolvido')),
    );
    expect(
      of('atu', StudyActivity.theory).map((b) => b.reason),
      everyElement(startsWith('Retrospectiva')),
    );
    for (final key in ['psico', 'did', 'atu', 'edu', 'pt']) {
      expect(
        of(key).where((b) => b.reason!.contains('xemplo resolvido')),
        isEmpty,
        reason: key,
      );
    }
    expect(of('pt').where(isRecall), isEmpty);
    expect(of('pt', StudyActivity.theory), isEmpty);
    for (final b in of('mat', StudyActivity.flashcards)) {
      expect(b.reason, contains('fórmulas'));
    }
  });

  test('R5: pouca teoria no fim e nada novo na última semana', () {
    final late = blocks.where((b) => _daysToExam(b.date) <= 14);
    expect(
      sumMinutes(late.where((b) => b.activity == StudyActivity.theory)),
      lessThan(sumMinutes(late) * .1),
    );
    final noNew = noNewDays(_daysToExam(days.first.date));
    final seen = <(String, String?)>{};
    for (final b in blocks.where(_studies)) {
      if (seen.add((b.subjectKey, b.topic))) {
        expect(
          _daysToExam(b.date),
          greaterThan(noNew),
          reason: '${dayLabel(b.date)} ${b.subjectKey} ${b.topic}',
        );
      }
    }
  });

  test('R6: o bloco de questões inclui a correção', () {
    for (final b in blocks.where(
      (b) => b.activity == StudyActivity.questions,
    )) {
      expect(b.reason, contains('min de correção'));
    }
  });

  test('R7: diagnóstico, simulados espaçados e sempre corrigidos', () {
    final diagnostic = blocks.singleWhere((b) => b.topic == diagnosticTopic);
    expect(diagnostic.date.difference(days.first.date).inDays, lessThan(3));
    final full = blocks.where(isFullMock).toList();
    expect(full.length, greaterThanOrEqualTo(2));
    for (var i = 1; i < full.length; i++) {
      expect(
        full[i].date.difference(full[i - 1].date).inDays,
        inInclusiveRange(10, 14),
      );
    }
    expect(_daysToExam(full.last.date), inInclusiveRange(7, 10));
    expect(blocks.where((b) => b.topic == miniMockTopic), isNotEmpty);
    for (final mock in blocks.where(
      (b) => b.activity == StudyActivity.mockExam,
    )) {
      expect(mock.subjectKey, wholeExamKey);
      expect(_daysToExam(mock.date), greaterThan(2));
      final next = days.firstWhere(
        (day) => day.date.isAfter(mock.date) && day.blocks.isNotEmpty,
      );
      final corrected = [
        for (final b in blocks.where(isCorrection))
          if (b.topic == null && (b.date == mock.date || b.date == next.date))
            b,
      ];
      expect(
        sumMinutes(corrected),
        greaterThanOrEqualTo(mock.minutes * .4),
        reason: dayLabel(mock.date),
      );
    }
    for (final mock in full) {
      final retry = blocks.where((b) {
        final after = b.date.difference(mock.date).inDays;
        return b.topic == mockRetryTopic && after >= 1 && after <= 3;
      });
      expect(retry, isNotEmpty, reason: dayLabel(mock.date));
    }
  });

  test('R8: o motivo cita o diagnóstico e há um reforço por semana', () {
    String reasons(String key) => blocks
        .where((b) => b.subjectKey == key)
        .map((b) => b.reason)
        .join('\n');
    expect(
      reasons('mat'),
      contains('Você errou 6 de 10 em Porcentagem no diagnóstico'),
    );
    expect(reasons('psico'), contains('Psicopedagogia no diagnóstico'));
    expect(
      reasons('psico'),
      contains('40% de acerto, o mais baixo da matéria'),
    );
    expect(reasons('atu'), contains('6 de 10'));
    expect(blocks.where((b) => b.reason!.startsWith('Reforço')), isNotEmpty);
  });

  test('R9: uma redação por semana, corrigida e reescrita', () {
    final essays = blocks.where((b) => b.activity == StudyActivity.essay);
    for (final (i, plan) in long.weeks.indexed) {
      expect(
        plan.days
            .expand((day) => day.blocks)
            .where((b) => b.activity == StudyActivity.essay),
        isNotEmpty,
        reason: 'semana ${i + 1}',
      );
    }
    final rubric = blocks.firstWhere((b) => b.activity == StudyActivity.rubric);
    expect(rubric.date.isAfter(essays.first.date), isFalse);
    final themes = <String?>[];
    for (final essay in essays) {
      themes.add(essay.topic);
      final graded = blocks.singleWhere(
        (b) => b.activity == StudyActivity.grading && b.topic == essay.topic,
      );
      expect(graded.date.difference(essay.date).inDays, inInclusiveRange(0, 1));
      final rewrite = blocks.singleWhere(
        (b) => b.activity == StudyActivity.rewrite && b.topic == essay.topic,
      );
      expect(
        rewrite.date.difference(essay.date).inDays,
        inInclusiveRange(1, 3),
      );
    }
    expect(themes.toSet(), hasLength(themes.length));
    for (var i = 1; i < themes.length; i++) {
      expect(
        cetredeNews.contains(themes[i]),
        isNot(cetredeNews.contains(themes[i - 1])),
        reason: '${themes[i - 1]} e ${themes[i]}',
      );
    }
    expect(
      essays.where((b) => b.reason!.contains('outra pessoa')).length * 3,
      greaterThanOrEqualTo(essays.length),
    );
  });

  test('R10: feriado leve, tempo usado e blocos de tamanho razoável', () {
    for (final day in days) {
      if (isHoliday(day.date)) {
        expect(
          sumMinutes(day.blocks),
          lessThanOrEqualTo(day.availableMinutes ~/ 2),
          reason: dayLabel(day.date),
        );
      }
      for (final b in day.blocks) {
        final reason = '${dayLabel(day.date)} ${b.subjectKey} ${b.activity}';
        expect(b.minutes % 5, 0, reason: reason);
        expect(b.reason, isNotEmpty, reason: reason);
        if (b.activity == StudyActivity.questions) {
          expect(b.minutes, inInclusiveRange(20, 60), reason: reason);
        }
      }
    }
    final counted = days.where(
      (day) => _daysToExam(day.date) > 1 && !isHoliday(day.date),
    );
    expect(
      sumMinutes(counted.expand((day) => day.blocks)),
      greaterThanOrEqualTo(
        counted.fold(0, (n, day) => n + day.availableMinutes) * .9,
      ),
    );
  });

  test('R11: véspera leve e uma estratégia de prova', () {
    final eve = days.firstWhere((day) => _daysToExam(day.date) == 1);
    expect(eve.blocks, isNotEmpty);
    expect(sumMinutes(eve.blocks), lessThanOrEqualTo(maxEveStudy));
    for (final b in eve.blocks) {
      expect(_studies(b), isFalse, reason: '${b.subjectKey} ${b.activity}');
    }
    expect(
      blocks.where(
        (b) =>
            b.activity == StudyActivity.strategy && b.topic != logisticsTopic,
      ),
      hasLength(1),
    );
    expect(days.firstWhere((day) => day.date == _examDate).blocks, isEmpty);
  });

  test('R12: a sete dias, diagnóstico, parcial, cobertura e redações', () {
    final all = week.blocks;
    expect(
      weekDays.expand((day) => day.issues).map((i) => i.kind),
      contains(CalendarIssueKind.emergency),
    );
    final first = weekDays.firstWhere((day) => day.availableMinutes > 0);
    final diagnostic = all.singleWhere((b) => b.topic == diagnosticTopic);
    expect(diagnostic.date, first.date);
    final correction = first.blocks.where(isCorrection);
    expect(
      diagnostic.minutes + sumMinutes(correction),
      lessThanOrEqualTo(sumMinutes(all) * .15),
    );
    expect(all.where(isFullMock), isEmpty);
    final partial = all.singleWhere((b) => b.topic == partialTopic);
    final sitting = sumMinutes(
      all.where(
        (b) =>
            b.date == partial.date &&
            (b.activity == StudyActivity.mockExam ||
                b.activity == StudyActivity.essay),
      ),
    );
    expect(sitting, greaterThanOrEqualTo(_exam.durationMinutes! ~/ 2));
    final opened = _contacts(all.where(_studies), 'psico');
    expect(opened.length, greaterThanOrEqualTo(5));
    expect(
      opened.keys,
      containsAll([psicoAssessment, psicoDisorders, psicoIntervention]),
    );
    expect(all.where((b) => b.activity == StudyActivity.essay), hasLength(2));
    expect(all.where((b) => b.activity == StudyActivity.grading), hasLength(2));
    final rest = weekDays.first;
    expect(rest.blocks.single.reason, startsWith(optionalPrefix));
    expect(rest.blocks.single.minutes, inInclusiveRange(30, 45));
  });

  test('revisão e cartões só depois do primeiro estudo do tópico', () {
    final studied = <(String, String?)>{};
    for (final day in days) {
      for (final b in day.blocks.where(isRecall)) {
        expect(
          studied,
          contains((b.subjectKey, b.topic)),
          reason: '${dayLabel(day.date)} ${b.subjectKey} ${b.topic}',
        );
      }
      for (final b in day.blocks.where(_studies)) {
        studied.add((b.subjectKey, b.topic));
      }
    }
    expect(blocks.where(isRecall), isNotEmpty);
  });

  test('desempenho ruim em Matemática aumenta o tempo dela', () {
    Run plan(double math) =>
        run(cetrede(weeks: 3, results: true, skill: {'mat': math}));
    int math(Run result) => sumMinutes(
      result.weeks
          .skip(1)
          .expand((week) => week.days)
          .expand((day) => day.blocks)
          .where((b) => b.subjectKey == 'mat'),
    );
    expect(math(plan(.05)), greaterThan(math(plan(.95))));
  });
}
