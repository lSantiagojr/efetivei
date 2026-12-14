import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_allocation.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_regime.dart';
import 'package:flutter_test/flutter_test.dart';

Goal _goal(Iterable<String> subjects) => Goal(
  exam: 'Teste',
  levels: {for (final key in subjects) key: SubjectLevel.medium},
);

void main() {
  test('o dia usa todo o tempo, até o teto de 6 h', () {
    expect(studyBudget(0), 0);
    expect(studyBudget(27), 27);
    expect(studyBudget(360), 360);
    expect(studyBudget(1440), 360);
  });

  test('feriado usa metade do dia e a véspera tem teto', () {
    final common = DateTime.utc(2026, 12, 14);
    expect(dayCapacity(common, 240, 30), 240);
    expect(dayCapacity(common, 243, 30), 240);
    expect(dayCapacity(DateTime.utc(2026, 12, 25), 240, 23), 120);
    expect(dayCapacity(common, 240, 1), 120);
    expect(dayCapacity(common, 600, 1), maxEveStudy);
  });

  test('dias curtos têm menos blocos e matérias', () {
    expect(dayRules(40), (activities: 2, subjects: 2));
    expect(dayRules(90), (activities: 4, subjects: 2));
    expect(dayRules(150), (activities: 6, subjects: 3));
    expect(dayRules(360), (activities: 12, subjects: 7));
  });

  test('os acertos corrigem o nível declarado aos poucos', () {
    expect(subjectMastery(SubjectLevel.never, 0, 0), .35);
    expect(subjectMastery(SubjectLevel.never, 20, 20), closeTo(.675, 1e-9));
  });

  test('as fatias somam o tempo todo e respeitam os limites', () {
    const bounds = {
      'a': (dominantFloor, maxSubjectShare),
      'b': (minSubjectShare, maxSubjectShare),
      'c': (minSubjectShare, strongShare),
    };
    final shares = boundedShares({'a': .1, 'b': .8, 'c': .1}, bounds);
    expect(shares.values.reduce((a, b) => a + b), closeTo(1, 1e-9));
    for (final MapEntry(:key, :value) in shares.entries) {
      expect(value, greaterThanOrEqualTo(bounds[key]!.$1 - 1e-9), reason: key);
      expect(value, lessThanOrEqualTo(bounds[key]!.$2 + 1e-9), reason: key);
    }
  });

  test('o mínimo ameaçado aumenta a fatia da matéria', () {
    double share(int correct) => subjectInfo(_goal(['a', 'b', 'c']), {
      'a': StudyInventory(weight: 3),
      'b': StudyInventory(minimumCorrect: 5, correct: correct, attempted: 100),
      'c': StudyInventory(weight: 2),
    })['b']!.target;
    expect(share(20), greaterThan(share(90)));
  });

  test('o regime depende do prazo', () {
    expect(regimeFor(10), StudyRegime.emergency);
    expect(regimeFor(42), StudyRegime.short);
    expect(regimeFor(120), StudyRegime.standard);
    expect(regimeFor(121), StudyRegime.long);
    expect(regimeFor(null), StudyRegime.long);
    expect(noNewDays(5), 1);
    expect(noNewDays(20), 4);
    expect(noNewDays(200), 7);
  });

  test('o intervalo de retomada acompanha o prazo', () {
    expect(retakeInterval(1, 60), 1);
    expect(retakeInterval(3, 10), 2);
    expect(retakeInterval(3, 40), 6);
    expect(retakeInterval(3, 41), nearRetakeCap - 1);
    expect(retakeInterval(3, 200), farRetakeCap);
  });
}
