import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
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

  test('as matérias por dia seguem o tempo disponível', () {
    expect(subjectsPerDay(40, 25), 1);
    expect(subjectsPerDay(100, 70), 2);
    expect(subjectsPerDay(101, 70), 3);
    expect(subjectsPerDay(240, 200), 3);
    expect(subjectsPerDay(241, 200), 4);
    expect(subjectsPerDay(1440, 360), 6);
  });

  test('a repartição começa no mínimo, segue a prioridade e o teto', () {
    expect(splitMinutes(100, {'a': 3, 'b': 1}, {'a': 120, 'b': 120}), {
      'a': 75,
      'b': 25,
    });
    expect(splitMinutes(200, {'a': 3, 'b': 1}, {'a': 90, 'b': 90}), {
      'a': 90,
      'b': 90,
    });
  });

  test('os acertos corrigem o nível declarado aos poucos', () {
    expect(subjectMastery(SubjectLevel.never, 0, 0), .35);
    expect(subjectMastery(SubjectLevel.never, 20, 20), closeTo(.675, 1e-9));
    expect(
      subjectPriority(1, subjectMastery(SubjectLevel.easy, 200, 200)),
      closeTo(.05, 1e-9),
    );
  });

  test('o teto semanal só sobe quando há poucas matérias', () {
    expect(cappedShares({'a': 9, 'b': 1, 'c': 1, 'd': 1, 'e': 1})['a'], .3);
    final two = cappedShares({'a': 9, 'b': 1});
    expect(two['a'], closeTo(.6, 1e-9));
    expect(two['b'], closeTo(.4, 1e-9));
  });

  test('a proporção muda com a fase e com o foco', () {
    ActivityMix mix(int? days, double mastery, [StudyFocus? focus]) =>
        activityMix(
          focus: focus ?? StudyFocus.adaptive,
          daysToExam: days,
          mastery: mastery,
        );
    expect(mix(null, .35), (theory: 50, questions: 35, review: 15));
    expect(mix(200, .55), (theory: 30, questions: 50, review: 20));
    expect(mix(28, .35), (theory: 10, questions: 60, review: 30));
    expect(mix(null, .35, StudyFocus.finalReview).theory, 0);
    expect(maxIdleDays(null), 7);
    expect(maxIdleDays(5), 2);
    expect(maxIdleDays(60), 9);
    expect(maxIdleDays(365), 14);
  });
}
