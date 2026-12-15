import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_insights.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 28, 22);
  StudySession sample(
    int day,
    int hour,
    int hits, {
    String? id,
    String topic = 'Crase',
    StudyActivity activity = StudyActivity.questions,
  }) => StudySession(
    id: id ?? '$day/$hour/$topic/$activity',
    startedAt: DateTime(2026, 12, day, hour),
    activity: activity,
    subjectKey: 'pt',
    topic: topic,
    attempted: 5,
    successful: hits,
  );
  test('compara turnos e dias apenas com evidência recorrente equivalente', () {
    final samples = [
      for (final d in [1, 8, 15]) sample(d, 8, 5),
      for (final d in [2, 9, 16]) sample(d, 19, 2),
    ];
    final result = analyzeStudySessions(samples.reversed, referenceLocal: now);
    expect(result.summaries.single.performance!.attempted, 30);
    final comparisons = result.suggestions
        .map((s) => s.comparison)
        .whereType<StudyTimingComparison>();
    expect(comparisons, hasLength(2));
    expect(
      comparisons.map((c) => c.suggested.group.shift),
      contains(StudyShift.morning),
    );
    expect(
      comparisons.map((c) => c.suggested.group.weekday),
      contains(DateTime.tuesday),
    );
    expect(comparisons.map((c) => c.differencePoints), everyElement(60));
    expect(
      analyzeStudySessions(
        samples.skip(1),
        referenceLocal: now,
      ).suggestions.where((s) => s.comparison != null),
      isEmpty,
    );
  });
  test(
    'filtra janela, duplicatas e futuro sem misturar assuntos e ferramentas',
    () {
      final rows = [
        for (final d in [1, 2, 3]) ...[
          sample(d, 8, 5),
          sample(d, 8, 5),
          sample(d, 18, 0, topic: 'Pontuação'),
          sample(d, 18, 0, activity: StudyActivity.flashcards),
          sample(d, 18, 1, activity: StudyActivity.mockExam),
        ],
        sample(0, 19, 0),
        sample(28, 23, 0),
        StudySession(
          id: 'texto',
          startedAt: now,
          subjectKey: 'pt',
          activity: StudyActivity.essay,
          durationSeconds: 900,
        ),
      ];
      final result = analyzeStudySessions(rows, referenceLocal: now);
      expect(result.summaries, hasLength(5));
      expect(result.summaries.last.performance, isNull);
      expect(result.summaries.last.totalDurationSeconds, 900);
      expect(
        result.suggestions.map((s) => s.action),
        unorderedEquals([
          StudySuggestionAction.maintainPractice,
          StudySuggestionAction.practiceQuestions,
          StudySuggestionAction.revisitForgottenCards,
          StudySuggestionAction.reviewMockExamErrors,
        ]),
      );
      expect(result.suggestions.first.evidence.performance!.attempted, 15);
    },
  );
}
