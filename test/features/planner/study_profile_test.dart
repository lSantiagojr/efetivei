import 'package:flutter_test/flutter_test.dart';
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
}
