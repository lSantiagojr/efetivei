import 'package:flutter_test/flutter_test.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';

void main() {
  group('StudyProfile', () {
    test('uses an immutable Monday-to-Sunday weekly schedule', () {
      final minutes = [10, 20, 30, 40, 50, 60, 70];
      final profile = StudyProfile(dailyMinutes: minutes);
      minutes[0] = 99;

      expect(profile.dailyMinutes, [10, 20, 30, 40, 50, 60, 70]);
      expect(() => profile.dailyMinutes[0] = 1, throwsUnsupportedError);
      for (var weekday = 1; weekday <= 7; weekday++) {
        expect(
          profile.availableOn(DateTime(2026, 1, 5 + weekday - 1)),
          weekday * 10,
        );
      }
    });

    test('rejects schedules outside seven days or minute limits', () {
      expect(
        () => StudyProfile(dailyMinutes: List.filled(6, 0)),
        throwsArgumentError,
      );
      expect(
        () => StudyProfile(dailyMinutes: List.filled(8, 0)),
        throwsArgumentError,
      );
      for (final value in [-1, 1441]) {
        expect(
          () => StudyProfile(dailyMinutes: [value, 0, 0, 0, 0, 0, 0]),
          throwsArgumentError,
        );
      }
      expect(
        () => allocateStudy(
          minutes: 1441,
          level: SubjectLevel.medium,
          strategy: const StudyStrategy(),
          hasQuestions: true,
          hasReview: true,
        ),
        throwsRangeError,
      );
    });

    test('supports a full week pause', () {
      final profile = StudyProfile(dailyMinutes: List.filled(7, 0));
      expect(profile.dailyMinutes, everyElement(0));
      expect(profile.availableOn(DateTime(2026, 1, 5)), 0);
    });

    test('stops availability on and after the exam date', () {
      final profile = StudyProfile(dailyMinutes: List.filled(7, 90));
      expect(
        profile.availableOn(
          DateTime(2026, 3, 8),
          examDate: DateTime(2026, 3, 9),
        ),
        90,
      );
      expect(
        profile.availableOn(
          DateTime(2026, 3, 9),
          examDate: DateTime(2026, 3, 9),
        ),
        0,
      );
      expect(
        profile.availableOn(
          DateTime(2026, 3, 10),
          examDate: DateTime(2026, 3, 9),
        ),
        0,
      );
    });
  });

  group('StudyStrategy JSON', () {
    test('round trips the strict shared strategy fields', () {
      const strategy = StudyStrategy(
        schedule: ScheduleMode.fixed,
        focus: StudyFocus.questions,
        interleave: true,
        spacedReview: false,
      );
      expect(strategy.toJson(), {
        'version': 1,
        'schedule': 'fixed',
        'focus': 'questions',
        'interleave': true,
        'spacedReview': false,
      });
      expect(
        StudyStrategy.fromJson(strategy.toJson()).toJson(),
        strategy.toJson(),
      );
    });

    test('rejects malformed, unknown, extra, or private JSON fields', () {
      const valid = {
        'version': 1,
        'schedule': 'cycle',
        'focus': 'adaptive',
        'interleave': false,
        'spacedReview': true,
      };
      final invalid = [
        null,
        <String, Object>{...valid, 'version': 2},
        <String, Object>{...valid, 'schedule': 'unknown'},
        <String, Object>{...valid, 'focus': 'unknown'},
        <String, Object>{...valid, 'interleave': 'false'},
        <String, Object>{...valid, 'privateAvailability': 120},
        <String, Object>{...valid, 'results': []},
      ];
      for (final json in invalid) {
        expect(() => StudyStrategy.fromJson(json), throwsFormatException);
      }
      expect(
        StudyStrategy.fromJson(valid).toJson().keys,
        unorderedEquals(valid.keys),
      );
    });
  });

  group('allocateStudy', () {
    test('covers each subject level with conserved minutes', () {
      const strategy = StudyStrategy();
      for (final level in SubjectLevel.values) {
        final result = allocateStudy(
          minutes: 101,
          level: level,
          strategy: strategy,
          hasQuestions: true,
          hasReview: true,
        );
        expect(result.theory + result.questions + result.review, 101);
        expect(result.theory, greaterThanOrEqualTo(0));
        expect(result.questions, greaterThanOrEqualTo(0));
        expect(result.review, greaterThanOrEqualTo(0));
      }
    });

    test('applies each focus and conserves allocated minutes', () {
      for (final focus in StudyFocus.values) {
        final result = allocateStudy(
          minutes: 100,
          level: SubjectLevel.medium,
          strategy: StudyStrategy(focus: focus),
          hasQuestions: true,
          hasReview: true,
        );
        expect([
          result.theory,
          result.questions,
          result.review,
        ], everyElement(greaterThanOrEqualTo(0)));
        expect(result.theory + result.questions + result.review, 100);
      }
    });

    test('redistributes time when questions or review are unavailable', () {
      final noQuestions = allocateStudy(
        minutes: 100,
        level: SubjectLevel.medium,
        strategy: const StudyStrategy(),
        hasQuestions: false,
        hasReview: true,
      );
      expect(noQuestions.questions, 0);
      expect(noQuestions.theory + noQuestions.review, 100);

      final noReview = allocateStudy(
        minutes: 100,
        level: SubjectLevel.medium,
        strategy: const StudyStrategy(),
        hasQuestions: true,
        hasReview: false,
      );
      expect(noReview.review, 0);
      expect(noReview.theory + noReview.questions, 100);
    });

    test('keeps time free when review only has no review content', () {
      expect(
        allocateStudy(
          minutes: 75,
          level: SubjectLevel.hard,
          strategy: const StudyStrategy(),
          hasQuestions: true,
          hasReview: false,
          reviewOnly: true,
        ),
        (theory: 0, questions: 0, review: 0),
      );
    });

    test('assigns all time to available review in review-only mode', () {
      expect(
        allocateStudy(
          minutes: 75,
          level: SubjectLevel.easy,
          strategy: const StudyStrategy(),
          hasQuestions: false,
          hasReview: true,
          reviewOnly: true,
        ),
        (theory: 0, questions: 0, review: 75),
      );
    });
  });
}
