import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 12, 14);
  const levels = {'pt': SubjectLevel.never, 'dc': SubjectLevel.easy};
  const goal = Goal(exam: 'Teste', levels: levels);
  final profile = StudyProfile(dailyMinutes: List.filled(7, 80));
  final inventory = {
    for (final key in levels.keys)
      key: StudyInventory(
        weight: key == 'pt' ? 3 : 1,
        topics: {
          StudyActivity.theory: ['A', 'B'],
          StudyActivity.questions: ['A', 'B'],
          StudyActivity.flashcards: ['C'],
          StudyActivity.review: ['Manual'],
        },
        spacedReviewTopics: ['Erro'],
      ),
  };
  test('pesos, rodízio, pausa e corte no dia da prova', () {
    final week = generateStudyCalendar(
      startDate: monday,
      goal: Goal(
        exam: 'Teste',
        levels: levels,
        examDate: DateTime(2026, 12, 17, 14),
      ),
      profile: profile,
      inventory: inventory,
      pausedDates: [DateTime(2026, 12, 15)],
    );
    expect(week.days, hasLength(7));
    int minutes(StudyCalendarDay day, String subject) => day.blocks
        .where((b) => b.subjectKey == subject)
        .fold<int>(0, (n, b) => n + b.minutes);
    final first = week.days.first;
    expect(first.blocks.first.subjectKey, 'pt');
    expect(minutes(first, 'pt'), greaterThan(minutes(first, 'dc')));
    expect(minutes(first, 'dc'), greaterThanOrEqualTo(25));
    expect(week.days[1].blocks, isEmpty);
    expect(week.days[2].blocks, isNotEmpty);
    expect(
      week.days[2].blocks.map((b) => b.activity),
      isNot(contains(StudyActivity.theory)),
    );
    expect(week.days.skip(3).expand((d) => d.blocks), isEmpty);
    for (final day in week.days) {
      var end = 0;
      for (final block in day.blocks) {
        expect(block.startMinute, greaterThanOrEqualTo(end));
        end = block.endMinute;
        expect(end, lessThanOrEqualTo(day.availableMinutes));
      }
    }
  });
  test('agenda fixa preserva revisão manual mesmo com revisão automática', () {
    for (final spaced in [true, false]) {
      final week = generateStudyCalendar(
        startDate: monday,
        goal: goal,
        profile: StudyProfile(
          dailyMinutes: profile.dailyMinutes,
          strategy: StudyStrategy(
            schedule: ScheduleMode.fixed,
            spacedReview: spaced,
          ),
        ),
        inventory: inventory,
        reviewOnly: true,
        fixedWeekdays: {
          1: ['pt'],
        },
      );
      expect(week.days.first.blocks.first.topic, 'Manual');
      expect(week.days.skip(1).expand((d) => d.blocks), isEmpty);
    }
  });
  test('não inventa material de revisão', () {
    final week = generateStudyCalendar(
      startDate: monday,
      goal: goal,
      profile: profile,
      inventory: {},
      reviewOnly: true,
      days: 1,
    );
    expect(week.days.single.freeMinutes, 80);
    expect(week.days.single.blocks, isEmpty);
    expect(week.days.single.issues, isNotEmpty);
  });
  test('reservas idênticas são únicas e conflitos ficam visíveis', () {
    StudyCalendarBlock reserve(int start) => StudyCalendarBlock(
      date: monday,
      startMinute: start,
      minutes: 30,
      subjectKey: 'pt',
      activity: StudyActivity.freeStudy,
      state: CalendarBlockState.fixed,
    );
    final plan = generateStudyCalendar(
      startDate: monday,
      goal: goal,
      profile: profile,
      inventory: inventory,
      days: 1,
      reservations: [reserve(0), reserve(0), reserve(20), reserve(75)],
    ).days.single;
    expect(
      plan.blocks.where((b) => b.state == CalendarBlockState.fixed),
      hasLength(3),
    );
    expect(
      plan.issues.map((i) => i.kind),
      containsAll([
        CalendarIssueKind.overlappingReservations,
        CalendarIssueKind.outsideAvailability,
      ]),
    );
    for (final b in plan.blocks.where(
      (b) => b.state == CalendarBlockState.planned,
    )) {
      expect(b.startMinute, greaterThanOrEqualTo(50));
      expect(b.endMinute, lessThanOrEqualTo(75));
    }
  });
  test(
    'prova completa e redação exigem tempo, acervo e indicação do edital',
    () {
      final pool = {
        'pt': StudyInventory(
          mockExams: {'p1': null},
          topics: {
            StudyActivity.essay: ['Tema'],
          },
        ),
      };
      for (final essay in [false, true]) {
        final plan = generateStudyCalendar(
          startDate: monday,
          goal: Goal(
            exam: 'Teste',
            essay: essay,
            durationMinutes: 70,
            levels: levels,
          ),
          profile: profile,
          inventory: pool,
        );
        final blocks = plan.days.expand((d) => d.blocks);
        expect(
          blocks
              .where((b) => b.activity == StudyActivity.mockExam)
              .single
              .minutes,
          70,
        );
        expect(
          blocks.where((b) => b.activity == StudyActivity.essay),
          hasLength(essay ? 1 : 0),
        );
      }
    },
  );
}
