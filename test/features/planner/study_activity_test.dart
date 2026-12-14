import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  StudySession session(
    StudyActivity activity, {
    int total = 0,
    int hits = 0,
    int? seconds,
    DateTime? start,
  }) => StudySession(
    id: 'session',
    activity: activity,
    startedAt: start ?? DateTime(2026, 12, 13, 9),
    subjectKey: 'pt',
    durationSeconds: seconds,
    attempted: total,
    successful: hits,
  );

  test(
    'somente questões, simulados e cartões admitem contagem de sucessos',
    () {
      for (final activity in StudyActivity.values) {
        expect(session(activity, seconds: 60).attempted, 0);
        if (const {
          StudyActivity.questions,
          StudyActivity.mockExam,
          StudyActivity.flashcards,
        }.contains(activity)) {
          expect(session(activity, total: 4, hits: 3).successful, 3);
        } else {
          expect(
            () => session(activity, total: 4, hits: 3),
            throwsArgumentError,
          );
        }
      }
    },
  );
  test(
    'recusa medidas inconsistentes, vazias e horários sem conversão local',
    () {
      const q = StudyActivity.questions;
      expect(() => session(q), throwsArgumentError);
      expect(() => session(q, total: 2, hits: 3), throwsArgumentError);
      expect(() => session(q, total: 1, seconds: -1), throwsArgumentError);
      expect(
        () => session(q, total: 1, start: DateTime.utc(2026)),
        throwsArgumentError,
      );
    },
  );
}
