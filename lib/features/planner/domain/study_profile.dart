import 'availability.dart';

enum ScheduleMode { cycle, fixed }

enum StudyFocus { adaptive, questions, finalReview }

/// Parte compartilhável da estratégia. Disponibilidade e resultados são privados.
class StudyStrategy {
  const StudyStrategy({
    this.schedule = ScheduleMode.cycle,
    this.focus = StudyFocus.adaptive,
    this.interleave = false,
    this.spacedReview = true,
  });

  final ScheduleMode schedule;
  final StudyFocus focus;
  final bool interleave;
  final bool spacedReview;

  Map<String, Object> toJson() => {
    'version': 1,
    'schedule': schedule.name,
    'focus': focus.name,
    'interleave': interleave,
    'spacedReview': spacedReview,
  };

  factory StudyStrategy.fromJson(Object? input) {
    if (input
        case {
          'version': int version,
          'schedule': String schedule,
          'focus': String focus,
          'interleave': bool interleave,
          'spacedReview': bool spaced,
        }
        when version == 1 && input.length == 5) {
      for (final mode in ScheduleMode.values) {
        for (final target in StudyFocus.values) {
          if (mode.name == schedule && target.name == focus) {
            return StudyStrategy(
              schedule: mode,
              focus: target,
              interleave: interleave,
              spacedReview: spaced,
            );
          }
        }
      }
    }
    throw const FormatException('Estratégia inválida ou versão incompatível.');
  }
}

class StudyProfile {
  StudyProfile({
    required List<int> dailyMinutes,
    this.strategy = const StudyStrategy(),
  }) : dailyMinutes = List.unmodifiable(dailyMinutes) {
    if (dailyMinutes.length != 7 ||
        dailyMinutes.any((m) => m < 0 || m > maximumDailyAvailabilityMinutes)) {
      throw ArgumentError.value(dailyMinutes, 'dailyMinutes');
    }
  }

  /// Segunda a domingo. Uma semana zerada representa uma pausa.
  final List<int> dailyMinutes;
  final StudyStrategy strategy;

  int availableOn(DateTime day, {DateTime? examDate}) {
    if (examDate != null) {
      final date = DateTime.utc(day.year, day.month, day.day);
      final limit = DateTime.utc(examDate.year, examDate.month, examDate.day);
      if (!date.isBefore(limit)) return 0;
    }
    return dailyMinutes[day.weekday - 1];
  }
}
