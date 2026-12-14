// Regressão com um aluno real: Psicopedagogo, Prefeitura de Boa Viagem (CE),
// CETREDE, prova em 17/01/2027. Cinco semanas seguidas, como no app.
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_regime.dart';
import 'package:flutter_test/flutter_test.dart';

import 'personas.dart';

const _topics = cetredeTopics;
const _themes = cetredeThemes;
const _levels = cetredeLevels;
final _exam = cetredeExam;
final _examDate = cetredeExamDate;

void main() {
  late final List<StudyCalendar> weeks;
  late final List<StudyCalendarDay> days;
  late final List<StudyCalendarBlock> blocks;

  setUpAll(() {
    final result = run(cetrede());
    weeks = result.weeks;
    days = [for (final week in weeks) ...week.days];
    blocks = result.blocks;
    writePlan('build/cenario_cetrede.md', 'Cenário CETREDE', result);
    writePlan(
      'build/cenario_cetrede_7dias.md',
      'Cenário CETREDE a 7 dias',
      run(cetrede(start: DateTime.utc(2027, 1, 10), weeks: 1)),
    );
  });

  test('o peso na nota vem dos blocos do edital', () {
    final grade = _exam.gradeShares;
    expect(grade.subjects['psico'], closeTo(.6, 1e-9));
    expect(grade.subjects['pt'], closeTo(.04, 1e-9));
    expect(grade.essay, closeTo(.2, 1e-9));
    expect(grade.estimated, {'pt', 'mat', 'atu', 'edu', 'did'});
  });

  test('Psicopedagogia recebe a maior fatia do estudo regular', () {
    final regular = blocks.where(
      (b) => b.activity != StudyActivity.mockExam && !isCorrection(b),
    );
    int of(String key) => sumMinutes(regular.where((b) => b.subjectKey == key));
    expect(of('psico'), greaterThanOrEqualTo(sumMinutes(regular) * .35));
    for (final key in _levels.keys.where((key) => key != 'psico')) {
      expect(of('psico'), greaterThan(of(key)), reason: key);
      expect(of(key), greaterThan(0), reason: key);
    }
  });

  test(
    'todos os tópicos de Psicopedagogia entram antes das últimas semanas',
    () {
      final seen = {
        for (final b in blocks)
          if (b.subjectKey == 'psico' &&
              b.date.isBefore(DateTime.utc(2027, 1, 4)))
            if (b.activity == StudyActivity.theory ||
                b.activity == StudyActivity.questions)
              b.topic,
      };
      expect(seen, containsAll(_topics['psico']!));
    },
  );

  test('uma redação por semana e a reescrita na semana seguinte', () {
    for (final (i, week) in weeks.indexed) {
      final essays = week.days
          .expand((day) => day.blocks)
          .where((b) => b.activity == StudyActivity.essay);
      final full = essays.where((b) => b.minutes >= 50);
      expect(full, hasLength(1), reason: 'semana ${i + 1}');
      expect(full.single.minutes, lessThanOrEqualTo(60));
      expect(
        essays.where((b) => b.minutes <= 30),
        hasLength(i == 0 ? 0 : 1),
        reason: 'reescrita da semana ${i + 1}',
      );
    }
  });

  test('simulados: poucos, longe da prova e sempre corrigidos', () {
    final full = blocks.where(isFullMock).toList();
    expect(full, isNotEmpty);
    expect(full.length, lessThanOrEqualTo(3));
    expect(sumMinutes(full), lessThanOrEqualTo(sumMinutes(blocks) * .2));
    for (var i = 1; i < full.length; i++) {
      expect(
        full[i].date.difference(full[i - 1].date).inDays,
        greaterThanOrEqualTo(14),
      );
    }
    expect(
      _examDate.difference(full.last.date).inDays,
      inInclusiveRange(7, 10),
    );
    final diagnostic = blocks.where((b) => b.topic == diagnosticTopic).single;
    expect(diagnostic.minutes, inInclusiveRange(90, 120));
    expect(diagnostic.date.isBefore(DateTime.utc(2026, 12, 21)), isTrue);
    for (final mock in blocks.where(
      (b) => b.activity == StudyActivity.mockExam,
    )) {
      expect(mock.subjectKey, wholeExamKey);
      expect(_examDate.difference(mock.date).inDays, greaterThan(2));
      final next = days.firstWhere(
        (day) => day.date.isAfter(mock.date) && day.blocks.isNotEmpty,
      );
      final correction = next.blocks.where(isCorrection).single;
      expect(correction.minutes, inInclusiveRange(30, 45));
      expect(
        correction.reason,
        'Corrigir o simulado: pontuar e separar erros e chutes',
      );
    }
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
      for (final b in day.blocks) {
        if (b.activity == StudyActivity.theory ||
            b.activity == StudyActivity.questions) {
          studied.add((b.subjectKey, b.topic));
        }
      }
    }
    expect(blocks.where(isRecall), isNotEmpty);
  });

  test('matéria difícil ou nova começa pela teoria', () {
    for (final key in ['mat', 'atu']) {
      final first = <String?, StudyActivity>{};
      for (final b in blocks.where((b) => b.subjectKey == key)) {
        first.putIfAbsent(b.topic, () => b.activity);
      }
      expect(first.values, everyElement(StudyActivity.theory), reason: key);
    }
  });

  test('durações em passos de 5 e poucas atividades por dia', () {
    for (final day in days) {
      expect(
        day.blocks.length,
        lessThanOrEqualTo(day.availableMinutes <= 120 ? 3 : 5),
        reason: dayLabel(day.date),
      );
      for (final b in day.blocks) {
        final reason = '${dayLabel(day.date)} ${b.subjectKey} ${b.activity}';
        expect(b.minutes % 5, 0, reason: reason);
        expect(b.reason, isNotEmpty, reason: reason);
        final range = switch (b.activity) {
          _ when isCorrection(b) => (20, 45),
          StudyActivity.mockExam => (90, 240),
          StudyActivity.essay => (20, 60),
          StudyActivity.review || StudyActivity.flashcards => (10, 15),
          StudyActivity.questions => (25, 35),
          _ => (25, 60),
        };
        expect(b.minutes, inInclusiveRange(range.$1, range.$2), reason: reason);
      }
    }
  });

  bool studies(StudyCalendarBlock b) =>
      b.activity == StudyActivity.theory ||
      b.activity == StudyActivity.questions;
  bool active(StudyCalendarBlock b) =>
      b.subjectKey != wholeExamKey &&
      (b.activity == StudyActivity.questions || isRecall(b));

  test('cada tópico novo é retomado de memória em 1 a 3 dias', () {
    final first = <(String, String?), DateTime>{};
    for (final b in blocks.where(studies)) {
      if (b.subjectKey == wholeExamKey) continue;
      first.putIfAbsent((b.subjectKey, b.topic), () => b.date);
    }
    for (final MapEntry(key: (subject, topic), value: date) in first.entries) {
      // Sem dia de estudo antes da prova não há onde retomar.
      if (!date.isBefore(_examDate.subtract(const Duration(days: 1)))) continue;
      expect(
        blocks.where(
          (b) =>
              active(b) &&
              b.subjectKey == subject &&
              b.topic == topic &&
              b.date.difference(date).inDays >= 1 &&
              b.date.difference(date).inDays <= 3,
        ),
        isNotEmpty,
        reason: '${dayLabel(date)} $subject $topic',
      );
    }
  });

  test('matéria que decide a nota abre tudo antes da reta final', () {
    final from = _examDate.subtract(
      Duration(
        days: finalStretchFor(_examDate.difference(days.first.date).inDays),
      ),
    );
    final seen = {
      for (final b in blocks.where(studies))
        if (b.subjectKey == 'psico' && b.date.isBefore(from)) b.topic,
    };
    final warned = {
      for (final day in days)
        for (final issue in day.issues)
          if (issue.kind == CalendarIssueKind.uncoveredTopic) issue.topic,
    };
    for (final topic in _topics['psico']!) {
      expect(seen.contains(topic) || warned.contains(topic), isTrue);
    }
    // Na reta final ela vira treino sem consulta.
    final closing = blocks.where(
      (b) =>
          b.subjectKey == 'psico' &&
          !isRecall(b) &&
          !b.date.isBefore(from) &&
          _examDate.difference(b.date).inDays > 2,
    );
    expect(closing, isNotEmpty);
    for (final b in closing) {
      expect(b.activity, StudyActivity.questions);
      expect(b.reason, contains('sem consulta e revisão da teoria dos erros'));
    }
  });

  test('a teoria de matéria difícil alterna exemplo e prática', () {
    final theory = blocks.where(
      (b) =>
          (b.subjectKey == 'mat' || b.subjectKey == 'atu') &&
          b.activity == StudyActivity.theory,
    );
    expect(theory, isNotEmpty);
    expect(
      theory.map((b) => b.reason),
      everyElement(startsWith(workedExampleReason)),
    );
  });

  test('redações rodam os temas e a última é inédita', () {
    final essays = blocks.where((b) => b.activity == StudyActivity.essay);
    final used = <String?>[];
    for (final essay in essays) {
      if (essay.minutes < 40) {
        expect(essay.topic, used.last, reason: 'reescrita usa o tema anterior');
        continue;
      }
      if (used.toSet().length < _themes.length) {
        expect(
          used,
          isNot(contains(essay.topic)),
          reason: dayLabel(essay.date),
        );
      }
      used.add(essay.topic);
    }
    expect(used.sublist(0, used.length - 1), isNot(contains(used.last)));
    expect(
      days.expand((day) => day.issues).map((i) => i.kind),
      isNot(contains(CalendarIssueKind.fewEssayThemes)),
    );
  });

  test('cada simulado completo é corrigido e depois refeito', () {
    for (final mock in blocks.where(isFullMock)) {
      final next = days.firstWhere(
        (day) => day.date.isAfter(mock.date) && day.blocks.isNotEmpty,
      );
      final correction = next.blocks.where(isCorrection).single;
      expect(correction.minutes, 45);
      final retry = blocks.where((b) {
        final after = b.date.difference(mock.date).inDays;
        return b.topic == mockRetryTopic && after >= 2 && after <= 4;
      }).single;
      expect(retry.date, isNot(next.date));
      expect(retry.minutes, inInclusiveRange(30, 45));
      expect(retry.reason, mockRetryReason);
    }
  });

  test('o tempo disponível é usado e segue o peso de cada matéria', () {
    final eve = _examDate.subtract(const Duration(days: 1));
    final counted = days.where((day) => day.date.isBefore(eve));
    final available = counted.fold(0, (n, day) => n + day.availableMinutes);
    final planned = sumMinutes(counted.expand((day) => day.blocks));
    expect(planned, greaterThanOrEqualTo(available * .85));

    final regular = blocks
        .where((b) => b.activity != StudyActivity.mockExam && !isCorrection(b))
        .toList();
    double share(String key) =>
        sumMinutes(regular.where((b) => b.subjectKey == key)) /
        sumMinutes(regular);
    expect(share('atu'), lessThanOrEqualTo(share('mat') + .02));
    expect(share('psico'), greaterThanOrEqualTo(.38));
  });

  test('fatias do v4: específica, teoria e revisão de memória', () {
    final regular = blocks.where(
      (b) => b.activity != StudyActivity.mockExam && !isCorrection(b),
    );
    final psico = sumMinutes(regular.where((b) => b.subjectKey == 'psico'));
    expect(psico / sumMinutes(regular), inInclusiveRange(.38, .45));
    final theory = blocks.where((b) => b.activity == StudyActivity.theory);
    expect(sumMinutes(theory), greaterThanOrEqualTo(sumMinutes(blocks) * .15));
    expect(
      sumMinutes(blocks.where(isRecall)),
      greaterThanOrEqualTo(sumMinutes(blocks) * .08),
    );
  });

  test(
    'matéria leve só repete tópico fora da retomada depois de ver todos',
    () {
      final closing = _examDate.subtract(
        Duration(
          days: finalStretchFor(_examDate.difference(days.first.date).inDays),
        ),
      );
      for (final key in _levels.keys.where((key) => key != 'psico')) {
        final first = <String?, DateTime>{};
        for (final b in blocks) {
          if (b.subjectKey != key || !b.date.isBefore(closing)) continue;
          final seen = first[b.topic];
          if (seen == null) {
            first[b.topic] = b.date;
          } else if (first.length < _topics[key]!.length) {
            expect(
              b.date.difference(seen).inDays,
              lessThanOrEqualTo(spacedRetakeDeadline),
              reason: '${dayLabel(b.date)} $key ${b.topic}',
            );
          }
        }
      }
    },
  );

  test('diagnóstico ruim em Matemática muda a semana seguinte', () {
    Run plan(double math) =>
        run(cetrede(weeks: 3, results: true, skill: {'mat': math}));
    final bad = plan(.05), good = plan(.95);
    List<String> second(Run result) => [
      for (final day in result.weeks[1].days)
        for (final b in day.blocks)
          '${b.date.day} ${b.subjectKey} ${b.activity.name} ${b.minutes}',
    ];
    int math(Run result) => sumMinutes(
      result.weeks
          .skip(1)
          .expand((week) => week.days)
          .expand((day) => day.blocks)
          .where((b) => b.subjectKey == 'mat'),
    );
    expect(second(bad), isNot(second(good)));
    // As retomadas da primeira semana seguram parte da segunda: o tempo a
    // mais aparece somando as duas semanas seguintes.
    expect(math(bad), greaterThan(math(good)));
  });

  test('a 7 dias da prova o plano é de emergência', () {
    final result = run(cetrede(start: DateTime.utc(2027, 1, 10), weeks: 1));
    final week = result.weeks.single;
    expect(result.blocks.where(isFullMock), isEmpty);
    final mini = result.blocks.where((b) => b.topic == miniMockTopic);
    expect(mini.length, lessThanOrEqualTo(1));
    for (final b in mini) {
      expect(b.minutes, inInclusiveRange(minMiniMock, maxMiniMock));
    }
    expect(
      result.blocks.where(
        (b) => b.activity == StudyActivity.essay && b.minutes >= minEssayBlock,
      ),
      hasLength(1),
    );
    expect(
      week.days.expand((day) => day.issues).map((i) => i.kind),
      contains(CalendarIssueKind.emergency),
    );
  });

  test('a véspera só tem revisão leve', () {
    final eve = days.firstWhere((day) => day.date == DateTime.utc(2027, 1, 16));
    expect(eve.blocks, isNotEmpty);
    expect(eve.blocks.every(isRecall), isTrue);
    expect(sumMinutes(eve.blocks), lessThanOrEqualTo(60));
    final exam = days.firstWhere((day) => day.date == _examDate);
    expect(exam.blocks, isEmpty);
  });

  test('o motivo mostra o peso real na nota', () {
    String reasons(String key) => blocks
        .where((b) => b.subjectKey == key)
        .map((b) => b.reason)
        .join('\n');
    expect(reasons('psico'), contains('Vale cerca de 60% da sua nota e'));
    expect(reasons('mat'), contains('4% da sua nota (estimado)'));
  });
}
