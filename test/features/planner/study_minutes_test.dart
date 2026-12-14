import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_allocation.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/planner/domain/study_regime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('o dia guarda folga, respeita o teto e não encolhe um bloco', () {
    expect(studyBudget(0), 0);
    expect(studyBudget(20), 20);
    expect(studyBudget(27), 25);
    expect(studyBudget(40), 35);
    expect(studyBudget(90), 80);
    expect(studyBudget(360), 310);
    expect(studyBudget(1440), 360);
    for (var available = 0; available <= 1440; available++) {
      final budget = studyBudget(available);
      expect(budget, inInclusiveRange(0, available < 360 ? available : 360));
    }
  });

  test('dias curtos têm menos atividades', () {
    // Até 45 min: uma atividade e uma revisão curta.
    expect(maxActivities(40), 2);
    expect(maxActivities(46), 3);
    expect(maxActivities(150), 3);
    expect(maxActivities(151), 5);
    expect(maxActivities(1440), 5);
  });

  test('os acertos corrigem o nível declarado aos poucos', () {
    expect(subjectMastery(SubjectLevel.never, 0, 0), .35);
    expect(subjectMastery(SubjectLevel.never, 20, 20), closeTo(.675, 1e-9));
  });

  test('a semana dá zero ou pelo menos um bloco, dentro do teto', () {
    SubjectInfo subject(double value, {double cap = .3}) => (
      weight: .2,
      mastery: .55,
      deficit: 0,
      value: value,
      topics: 6,
      core: false,
      eliminatory: false,
      cap: cap,
    );
    final info = {
      'a': subject(.3, cap: .5),
      for (final key in ['b', 'c', 'd', 'e']) key: subject(.03),
    };
    final full = allocateMinutes(info, 600);
    expect(full.values.reduce((a, b) => a + b), 600);
    expect(full['a'], inInclusiveRange(250, 300));
    expect(full.values, everyElement(greaterThanOrEqualTo(minPracticeBlock)));
    // Sem tempo para todas, quem vale menos fica com zero, nunca com pedaço.
    final short = allocateMinutes(info, 60);
    expect(short['a'], greaterThanOrEqualTo(25));
    expect(short.values.where((m) => m > 0), everyElement(greaterThan(20)));
    expect(short.values, contains(0));
  });

  test('o mínimo ameaçado aumenta a parte da matéria', () {
    Map<String, int> week(int correct) => allocateMinutes(
      subjectInfo(
        const Goal(
          exam: 'Teste',
          levels: {'a': SubjectLevel.medium, 'b': SubjectLevel.medium},
        ),
        {
          'a': StudyInventory(weight: 3),
          'b': StudyInventory(
            minimumCorrect: 5,
            correct: correct,
            attempted: 100,
          ),
        },
      ),
      300,
    );
    expect(week(20)['b'], greaterThan(week(90)['b']!));
  });

  test('o alvo por atividade muda com o regime, a fase e o foco', () {
    expect(regimeFor(10), StudyRegime.emergency);
    expect(regimeFor(42), StudyRegime.short);
    expect(regimeFor(120), StudyRegime.standard);
    expect(regimeFor(121), StudyRegime.long);
    expect(regimeFor(null), StudyRegime.long);
    for (final rules in regimeRules.values) {
      for (final mix in [rules.mix, rules.closing]) {
        expect(
          mix.theory +
              mix.questions +
              mix.correction +
              mix.recall +
              mix.essay +
              mix.timed,
          100,
        );
      }
    }
    final closing = targetMix(StudyRegime.short, closing: true);
    final base = targetMix(StudyRegime.short, closing: false);
    expect(closing.theory, lessThan(base.theory));
    expect(
      targetMix(
        StudyRegime.long,
        closing: false,
        focus: StudyFocus.finalReview,
      ).theory,
      0,
    );
    expect(maxIdleDays(null), 7);
    expect(maxIdleDays(5), 2);
    expect(maxIdleDays(60), 9);
    expect(maxIdleDays(365), 14);
  });
}
