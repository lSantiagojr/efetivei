import 'package:flutter_test/flutter_test.dart';
import 'package:efetivei/features/planner/domain/study_allocation.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/plan_audit.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';

import 'personas.dart';

void main() {
  test('risco em Gerais libera tempo da etapa segura', () {
    final p = cetrede();
    Map<String, SubjectInfo> info(int general, int core) => subjectInfo(
      p.goal,
      p.inventory({
        for (final key in p.subjects.keys)
          key: (100, key == 'psico' ? core : general),
      }),
    );
    final a = info(75, 55), b = info(35, 90);
    expect(a['psico']!.underMinimum, isTrue);
    expect(b['psico']!.underMinimum, isFalse);
    expect(b['mat']!.underMinimum, isTrue);
    expect(a['psico']!.target, greaterThan(b['psico']!.target));
    expect(b['psico']!.target, lessThan(.4));
  });

  test('a lacuna muda a ordem entre temas de mesma incidência', () {
    final p = cetrede(diagnosed: true);
    final info = subjectInfo(p.goal, p.inventory(const {}, true))['psico']!;
    double priority(String name) =>
        info.topics.singleWhere((t) => t.name == name).priority;
    expect(priority(psicoIntervention), greaterThan(priority(psicoAssessment)));
  });

  test('questões em dia curto interrompem o intervalo sem prática', () {
    final p = personas().singleWhere((p) => p.name.startsWith('45 min'));
    List<AuditViolation> idle(Set<int> practice) {
      final days = [
        for (var i = 0; i < 20; i++)
          (
            date: p.start.add(Duration(days: i)),
            // O décimo dia é curto.
            available: i == 10 ? 20 : 45,
            blocks: <StudyCalendarBlock>[
              if (practice.contains(i))
                for (final key in p.subjects.keys)
                  StudyCalendarBlock(
                    date: p.start.add(Duration(days: i)),
                    startMinute: 0,
                    subjectKey: key,
                    activity: StudyActivity.questions,
                    minutes: 20,
                    topic: '$key 1',
                    reason: 'Questões',
                  ),
            ],
          ),
      ];
      return auditPlan(
        days: days,
        goal: p.goal,
        profile: p.profile,
        inventory: p.inventory(),
      ).violations.where((v) => v.rule == AuditRule.idleEliminatory).toList();
    }

    expect(idle({0}), isNotEmpty);
    expect(idle({0, 10}), isEmpty);
  });

  test('o mesmo erro volta ao caderno em intervalos crescentes', () {
    final redo = <(String, String), List<DateTime>>{};
    for (final b in run(cetrede(diagnosed: true)).blocks) {
      if (b.reason == topicNotebookReason) {
        (redo[(b.subjectKey, b.topic!)] ??= []).add(b.date);
      }
    }
    expect(redo, isNotEmpty);
    for (final MapEntry(:key, value: dates) in redo.entries) {
      expect(dates.length, lessThanOrEqualTo(notebookRedoGaps.length + 1));
      for (var i = 1; i < dates.length; i++) {
        expect(
          dates[i].difference(dates[i - 1]).inDays,
          greaterThanOrEqualTo(notebookRedoGaps[i - 1]),
          reason: '$key',
        );
      }
    }
  });

  test('a sete dias, toda matéria da prova recebe ao menos uma dose', () {
    final plan = run(
      cetrede(start: DateTime.utc(2027, 1, 10), weeks: 1, diagnosed: true),
    );
    final seen = _required(plan.blocks).map((b) => b.subjectKey).toSet();
    expect(seen, containsAll(plan.persona.subjects.keys));
  });

  test('com 45 min por dia, tema aberto ganha volta', () {
    final plan = run(
      personas().singleWhere((p) => p.name.startsWith('45 min')),
    );
    final contacts = <(String, String), Set<DateTime>>{};
    for (final b in _required(plan.blocks)) {
      if (b.topic == null || b.subjectKey == wholeExamKey) continue;
      (contacts[(b.subjectKey, b.topic!)] ??= {}).add(b.date);
    }
    final once = contacts.values.where((dates) => dates.length == 1).length;
    expect(once / contacts.length, lessThan(.15));
  });

  test('emergência sem simulado no acervo mantém a redação', () {
    final start = DateTime.utc(2026, 12, 19);
    final plan = run(
      Persona(
        name: 'emergência sem simulado',
        start: start,
        exam: start.add(const Duration(days: 7)),
        minutes: const [120, 120, 120, 120, 40, 120, 90],
        weeks: 1,
        themes: const ['Tema 1', 'Tema 2'],
        essayShare: .2,
        subjects: {
          for (final (key, share) in [('a', .25), ('b', .75)])
            key: (
              name: key,
              level: SubjectLevel.hard,
              topics: ['$key 1', '$key 2', '$key 3'],
              share: share,
              minimum: null,
              ratio: null,
            ),
        },
      ),
    );
    expect(
      plan.blocks.where((b) => b.activity == StudyActivity.essay),
      isNotEmpty,
    );
  });

  test('15 matérias: todas aparecem e nenhuma regra dura quebra', () {
    final start = DateTime.utc(2026, 12, 14);
    final plan = run(
      Persona(
        name: '15 matérias',
        start: start,
        exam: start.add(const Duration(days: 84)),
        minutes: const [120, 120, 120, 120, 120, 240, 0],
        weeks: 12,
        themes: const ['Tema 1', 'Tema 2', 'Tema 3'],
        essayShare: .1,
        mockDuration: 240,
        results: true,
        subjects: {
          for (var i = 1; i <= 15; i++)
            'm$i': (
              name: 'm$i',
              level: SubjectLevel.values[i % 4],
              topics: [for (var j = 1; j <= 6; j++) 'm$i tema $j'],
              share: i <= 5 ? .12 : .04,
              minimum: null,
              ratio: null,
            ),
        },
      ),
    );
    final minutes = <String, int>{};
    for (final b in _required(plan.blocks)) {
      minutes[b.subjectKey] = (minutes[b.subjectKey] ?? 0) + b.minutes;
    }
    expect(minutes.keys, containsAll(plan.persona.subjects.keys));
    expect(auditRun(plan).violations, isEmpty);
    int sum(int from, int to) =>
        [for (var i = from; i <= to; i++) minutes['m$i']!]
            .fold(0, (a, b) => a + b);
    // Por matéria, as de peso 3x recebem claramente mais.
    expect(sum(1, 5) / 5, greaterThan(1.5 * sum(6, 15) / 10));
  });

  group('replanejamento na terceira semana', () {
    final persona = cetrede(weeks: 2, diagnosed: true);
    final past = run(persona).blocks;
    final start = persona.start.add(const Duration(days: 14));
    StudyCalendar plan(
      List<StudyCalendarBlock> history, {
      double general = .6,
      double core = .6,
    }) => generateStudyCalendar(
      startDate: start,
      days: 7,
      goal: persona.goal,
      profile: persona.profile,
      inventory: persona.inventory({
        for (final key in persona.subjects.keys)
          key: (60, (60 * (key == 'psico' ? core : general)).round()),
      }, true),
      cursor: 0,
      history: history,
    );
    Iterable<StudyCalendarBlock> all(StudyCalendar c) =>
        c.days.expand((d) => d.blocks);
    int general(StudyCalendar c) => sumMinutes(
      all(
        c,
      ).where((b) => b.subjectKey != wholeExamKey && b.subjectKey != 'psico'),
    );

    test('queda em Gerais no simulado aumenta o tempo de Gerais', () {
      final steady = plan(past), slump = plan(past, general: .3);
      expect(general(slump), greaterThan(general(steady)));
    });

    test('três dias perdidos não viram dívida', () {
      final lost = start.subtract(const Duration(days: 3));
      final kept = past.where((b) => b.date.isBefore(lost)).toList();
      final before = [...kept];
      final after = plan(kept);
      expect(kept, before);
      for (final day in after.days) {
        expect(sumMinutes(day.blocks), lessThanOrEqualTo(day.availableMinutes));
      }
      // Não passa do tempo de quem não faltou e retoma já no primeiro dia.
      expect(
        sumMinutes(all(after)),
        lessThanOrEqualTo(sumMinutes(all(plan(past))) + 15),
      );
      expect(after.days.first.blocks, isNotEmpty);
    });
  });
}

Iterable<StudyCalendarBlock> _required(List<StudyCalendarBlock> blocks) =>
    blocks.where((b) => !(b.reason?.startsWith(optionalPrefix) ?? false));
