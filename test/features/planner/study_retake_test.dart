import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// Segunda-feira.
final _monday = DateTime.utc(2026, 12, 14);

bool _isRecall(StudyCalendarBlock b) =>
    b.activity == StudyActivity.review ||
    b.activity == StudyActivity.flashcards;

void main() {
  test('45 min por dia, seis semanas, sem redação: nada quebra', () {
    const levels = {
      'pt': SubjectLevel.medium,
      'mat': SubjectLevel.never,
      'inf': SubjectLevel.easy,
    };
    const topics = ['A', 'B', 'C', 'D'];
    final inventory = {
      for (final key in levels.keys)
        key: StudyInventory(
          topics: const {
            StudyActivity.theory: topics,
            StudyActivity.questions: topics,
            StudyActivity.flashcards: ['A'],
          },
          spacedReviewTopics: const ['B'],
        ),
    };
    final history = <StudyCalendarBlock>[];
    var cursor = 0;
    for (var w = 0; w < 6; w++) {
      final week = generateStudyCalendar(
        startDate: _monday.add(Duration(days: 7 * w)),
        goal: Goal(
          exam: 'Teste',
          levels: levels,
          examDate: _monday.add(const Duration(days: 42)),
        ),
        profile: StudyProfile(dailyMinutes: List.filled(7, 45)),
        inventory: inventory,
        cursor: cursor,
        history: history,
      );
      cursor = week.nextCursor;
      for (final day in week.days) {
        expect(day.blocks.length, lessThanOrEqualTo(maxActivities(45)));
        for (final block in day.blocks) {
          expect(block.minutes % 5, 0);
          expect(block.reason, isNotEmpty);
          expect(block.endMinute, lessThanOrEqualTo(45));
          expect(block.activity, isNot(StudyActivity.essay));
        }
        history.addAll(day.blocks);
      }
    }
    final studied = <(String, String?), DateTime>{};
    for (final block in history) {
      final key = (block.subjectKey, block.topic);
      if (_isRecall(block)) {
        expect(studied[key]?.isBefore(block.date), isTrue, reason: '$key');
      } else {
        studied.putIfAbsent(key, () => block.date);
      }
    }
    expect(studied.keys.map((key) => key.$1).toSet(), levels.keys.toSet());
  });

  test('poucos temas de redação geram aviso', () {
    final week = generateStudyCalendar(
      startDate: _monday,
      goal: Goal(
        exam: 'Teste',
        essay: true,
        examDate: _monday.add(const Duration(days: 34)),
        levels: const {'pt': SubjectLevel.medium},
      ),
      profile: StudyProfile(dailyMinutes: List.filled(7, 120)),
      inventory: {
        'pt': StudyInventory(
          topics: const {
            StudyActivity.questions: ['Crase'],
            StudyActivity.essay: ['Um', 'Dois'],
          },
        ),
      },
    );
    expect(
      week.days.expand((day) => day.issues).map((issue) => issue.kind),
      contains(CalendarIssueKind.fewEssayThemes),
    );
  });

  test('a fatia muda no máximo cinco pontos por semana', () {
    final two = limitShift({'a': .7, 'b': .3}, {'a': .5, 'b': .5});
    expect(two['a'], closeTo(.55, 1e-9));
    expect(two['b'], closeTo(.45, 1e-9));
    final three = limitShift(
      {'a': .6, 'b': .2, 'c': .2},
      {'a': .2, 'b': .5, 'c': .3},
    );
    expect(three.values.reduce((a, b) => a + b), closeTo(1, 1e-9));
    expect(three['a'], closeTo(.25, 1e-9));
    // A sobra se divide entre quem ainda cabe no limite.
    expect(three['b'], closeTo(.475, 1e-9));
    expect(three['c'], closeTo(.275, 1e-9));
  });

  test('a semana gerada não salta em relação à anterior', () {
    const topics = ['A', 'B', 'C', 'D', 'E', 'F'];
    StudyInventory source(int correct) => StudyInventory(
      attempted: 100,
      correct: correct,
      topics: const {StudyActivity.questions: topics},
    );
    StudyCalendarBlock past(int daysAgo, String subject, int minutes) =>
        StudyCalendarBlock(
          date: _monday.subtract(Duration(days: daysAgo)),
          startMinute: subject == 'a' ? 0 : 120,
          minutes: minutes,
          subjectKey: subject,
          activity: StudyActivity.questions,
          topic: 'A',
        );
    final week = generateStudyCalendar(
      startDate: _monday,
      goal: const Goal(
        exam: 'Teste',
        levels: {'a': SubjectLevel.medium, 'b': SubjectLevel.medium},
      ),
      profile: StudyProfile(
        dailyMinutes: const [120, 120, 120, 120, 120, 0, 0],
      ),
      // 'a' é o ponto fraco, mas na semana anterior teve 40% do tempo.
      inventory: {'a': source(10), 'b': source(95)},
      history: [
        // O atraso de semanas antigas não pode ser cobrado de uma vez.
        for (var day = 8; day <= 21; day++) ...[
          past(day, 'a', 25),
          past(day, 'b', 100),
        ],
        for (var day = 3; day <= 7; day++) ...[
          past(day, 'a', 40),
          past(day, 'b', 60),
        ],
      ],
    );
    final blocks = week.days.expand((day) => day.blocks).toList();
    int minutes(Iterable<StudyCalendarBlock> list) =>
        list.fold(0, (total, block) => total + block.minutes);
    final share =
        minutes(blocks.where((b) => b.subjectKey == 'a')) / minutes(blocks);
    expect(share, inInclusiveRange(.35, .55));
  });

  test('a reta final encolhe em preparações curtas', () {
    expect(finalStretchFor(34), 14);
    expect(finalStretchFor(60), 20);
    expect(finalStretchFor(200), 28);
  });
}
