import 'dart:math' show max, min;

import '../../goal/domain/goal.dart';
import 'study_activity.dart';
import 'study_profile.dart';

/// Acervo elegível de uma matéria, identificado pela chave exata de [Goal.levels].
/// A ordem das listas indica preferência. Tópico nulo indica acervo da matéria
/// sem tópico específico. Revisões espaçadas já devem estar elegíveis no período.
final class StudyInventory {
  StudyInventory({
    this.weight = 1,
    Map<(StudyActivity, String?), String> contentKeys = const {},
    Map<StudyActivity, List<String?>> topics = const {},
    Iterable<String?> spacedReviewTopics = const [],
    Map<String, int?> mockExams = const {},
    this.essayMinutes = 30,
  }) : contentKeys = Map.unmodifiable(contentKeys),
       topics = Map.unmodifiable(
         topics.map(
           (activity, values) =>
               MapEntry(activity, List<String?>.unmodifiable(values)),
         ),
       ),
       spacedReviewTopics = List.unmodifiable(spacedReviewTopics),
       mockExams = Map.unmodifiable(mockExams) {
    if (!weight.isFinite || weight <= 0) {
      throw ArgumentError.value(weight, 'weight');
    }
    RangeError.checkValueInInterval(essayMinutes, 1, 1440, 'essayMinutes');
    if (this.topics.values.expand((values) => values).any(_blank) ||
        this.spacedReviewTopics.any(_blank) ||
        this.mockExams.entries.any(
          (entry) =>
              _blank(entry.key) || (entry.value != null && entry.value! <= 0),
        )) {
      throw ArgumentError('Acervo de estudo inválido.');
    }
  }

  final num weight;
  final Map<(StudyActivity, String?), String> contentKeys;

  /// [StudyActivity.review] contém os tópicos para revisão manual.
  /// [StudyActivity.essay] exige tema. Simulados usam [mockExams].
  final Map<StudyActivity, List<String?>> topics;
  final List<String?> spacedReviewTopics;

  /// ID da prova e duração em minutos. Nulo usa [Goal.durationMinutes].
  final Map<String, int?> mockExams;
  final int essayMinutes;
}

enum CalendarBlockState { planned, fixed, completed }

/// Reserva em minutos desde o início da janela de estudo do dia.
/// Datas representam dias civis e são devolvidas à meia-noite em UTC.
/// [contentId] identifica a prova ou a matéria de origem do conteúdo.
final class StudyCalendarBlock {
  StudyCalendarBlock({
    required DateTime date,
    required this.startMinute,
    required this.minutes,
    required this.subjectKey,
    required this.activity,
    this.topic,
    this.contentId,
    this.state = CalendarBlockState.planned,
  }) : date = _civil(date) {
    RangeError.checkValueInInterval(startMinute, 0, 1439, 'startMinute');
    RangeError.checkValueInInterval(minutes, 1, 1440, 'minutes');
    if (subjectKey.trim().isEmpty || _blank(topic) || _blank(contentId)) {
      throw ArgumentError('Identificação do bloco inválida.');
    }
  }

  final DateTime date;
  final int startMinute, minutes;
  final String subjectKey;
  final StudyActivity activity;
  final String? topic, contentId;
  final CalendarBlockState state;

  int get endMinute => startMinute + minutes;
}

/// Motivos de lacunas no plano ou de conflito nas reservas existentes.
enum CalendarIssueKind {
  noSubjects,
  unknownSubject,
  missingContent,
  missingDuration,
  alreadyReserved,
  insufficientTime,
  overlappingReservations,
  outsideAvailability,
}

/// Ocorrência no dia. `minutes`, quando informado, mede o tempo afetado.
/// Em conflitos, `block` identifica a reserva preservada que causou a ocorrência.
typedef StudyCalendarIssue = ({
  CalendarIssueKind kind,
  String? subjectKey,
  StudyActivity? activity,
  int? minutes,
  StudyCalendarBlock? block,
});

/// Um dia do horizonte, com reservas, plano gerado e minutos ainda vagos.
final class StudyCalendarDay {
  StudyCalendarDay._(
    this.date,
    this.availableMinutes,
    this.freeMinutes,
    Iterable<StudyCalendarBlock> blocks,
    Iterable<StudyCalendarIssue> issues,
  ) : blocks = List.unmodifiable(blocks),
      issues = List.unmodifiable(issues);

  final DateTime date;
  final int availableMinutes, freeMinutes;
  final List<StudyCalendarBlock> blocks;
  final List<StudyCalendarIssue> issues;
}

/// Resultado imutável. [nextCursor] é o índice a retomar em [Goal.levels].
final class StudyCalendar {
  StudyCalendar._(Iterable<StudyCalendarDay> days, this.nextCursor)
    : days = List.unmodifiable(days);

  final List<StudyCalendarDay> days;
  final int nextCursor;
}

/// Planeja de zero a sete dias civis consecutivos a partir de [startDate].
/// Em agenda fixa, [fixedWeekdays] usa DateTime.monday a DateTime.sunday.
/// No ciclo, [cursor] indica a primeira matéria na ordem de [Goal.levels].
/// O saldo diário é dividido por peso, com desempate pela ordem do dia. O
/// cursor avança após a primeira matéria que recebeu um novo bloco.
/// Passe apenas blocos concluídos ou fixados em [reservations], incluindo estudo
/// livre manual. Reservas repetidas no mesmo horário são preservadas uma vez.
/// [reviewOnly] restringe os novos blocos a revisão e cartões espaçados.
/// Redação e simulado podem ocupar um bloco cada no horizonte. O simulado
/// tem prioridade e precisa caber inteiro em um intervalo livre.
StudyCalendar generateStudyCalendar({
  required DateTime startDate,
  required Goal goal,
  required StudyProfile profile,
  required Map<String, StudyInventory> inventory,
  int days = 7,
  int cursor = 0,
  Map<int, List<String>> fixedWeekdays = const {},
  Iterable<DateTime> pausedDates = const [],
  Iterable<StudyCalendarBlock> reservations = const [],
  bool reviewOnly = false,
}) {
  RangeError.checkValueInInterval(days, 0, 7, 'days');
  RangeError.checkNotNegative(cursor, 'cursor');
  final start = _civil(startDate);
  final end = start.add(Duration(days: days));
  final pauses = pausedDates.map(_civil).toSet();
  final subjects = goal.levels.keys.toList();
  final cycling = profile.strategy.schedule == ScheduleMode.cycle;
  final byDate = <DateTime, Map<_ReservationKey, StudyCalendarBlock>>{};
  final reservedSpecials = <StudyActivity>{};
  for (final block in reservations) {
    if (block.state == CalendarBlockState.planned) {
      throw ArgumentError.value(block.state, 'reservations');
    }
    if (block.date.isBefore(start) || !block.date.isBefore(end)) continue;
    final daily = byDate.putIfAbsent(block.date, () => {});
    final key = (
      start: block.startMinute,
      minutes: block.minutes,
      content: _content(block),
    );
    if (block.state == CalendarBlockState.completed ||
        !daily.containsKey(key)) {
      daily[key] = block;
    }
    reservedSpecials.add(block.activity);
  }

  var next = cycling
      ? (subjects.isEmpty ? 0 : cursor % subjects.length)
      : cursor;
  final result = <StudyCalendarDay>[];
  final offsets = <(String, StudyActivity), int>{};
  for (
    var date = start;
    date.isBefore(end);
    date = date.add(const Duration(days: 1))
  ) {
    final plan = _DayPlan(
      date,
      pauses.contains(date)
          ? 0
          : profile.availableOn(date, examDate: goal.examDate),
      byDate[date]?.values ?? const [],
    );
    for (final block in plan.blocks) {
      if (!goal.levels.containsKey(block.subjectKey)) {
        plan.issue(CalendarIssueKind.unknownSubject, block: block);
      }
    }
    if (plan.available > 0 && plan.free > 0) {
      final order = cycling
          ? [...subjects.skip(next), ...subjects.take(next)]
          : (fixedWeekdays[date.weekday] ?? const <String>[]).toSet().toList();
      order.removeWhere((subject) {
        if (subject.trim().isNotEmpty && goal.levels.containsKey(subject)) {
          return false;
        }
        plan.issue(CalendarIssueKind.unknownSubject, subject: subject);
        return true;
      });
      if (order.isEmpty) {
        plan.issue(CalendarIssueKind.noSubjects);
      } else {
        if (!reviewOnly) {
          _reserveSpecials(plan, order, inventory, goal, reservedSpecials);
        }
        _scheduleSubjects(
          plan,
          order,
          inventory,
          goal,
          profile.strategy,
          reviewOnly,
          offsets,
        );
        if (cycling) {
          final used = order
              .where(
                (subject) => plan.blocks.any(
                  (block) =>
                      block.state == CalendarBlockState.planned &&
                      block.subjectKey == subject,
                ),
              )
              .firstOrNull;
          if (used != null) {
            next = (subjects.indexOf(used) + 1) % subjects.length;
          }
        }
      }
    }
    for (final block in plan.blocks) {
      final key = (block.subjectKey, block.activity);
      offsets[key] = (offsets[key] ?? 0) + 1;
    }
    final ordered = plan.blocks.indexed.toList()
      ..sort((a, b) {
        final start = a.$2.startMinute.compareTo(b.$2.startMinute);
        return start == 0 ? a.$1.compareTo(b.$1) : start;
      });
    result.add(
      StudyCalendarDay._(
        date,
        plan.available,
        plan.free,
        ordered.map((entry) => entry.$2),
        plan.issues,
      ),
    );
  }
  return StudyCalendar._(result, next);
}

typedef _Content = (String, StudyActivity, String?, String?);
typedef _ReservationKey = ({int start, int minutes, _Content content});
typedef _Gap = ({int start, int end});

DateTime _civil(DateTime date) => DateTime.utc(date.year, date.month, date.day);
bool _blank(String? value) => value != null && value.trim().isEmpty;
_Content _content(StudyCalendarBlock block) =>
    (block.subjectKey, block.activity, block.topic, block.contentId);

final class _DayPlan {
  _DayPlan(
    this.date,
    this.available,
    Iterable<StudyCalendarBlock> reservations,
  ) {
    if (available > 0) gaps.add((start: 0, end: available));
    // Inclui o tempo fora do orçamento ao medir sobreposições entre reservas.
    final lastEnd = reservations.fold(
      0,
      (end, block) => max(end, block.endMinute),
    );
    final unreserved = <_Gap>[(start: 0, end: lastEnd)];
    for (final block in reservations) {
      final newlyReserved = _take(
        unreserved,
        block.startMinute,
        block.endMinute,
      );
      final overlap = block.minutes - newlyReserved;
      if (overlap > 0) {
        issue(
          CalendarIssueKind.overlappingReservations,
          minutes: overlap,
          block: block,
        );
      }
      final inside = _take(gaps, block.startMinute, block.endMinute);
      final outside = block.endMinute - max<int>(available, block.startMinute);
      if (outside > 0) {
        issue(
          CalendarIssueKind.outsideAvailability,
          minutes: outside,
          block: block,
        );
      }
      usedMinutes += inside;
      blocks.add(block);
      content.add(_content(block));
    }
  }

  final DateTime date;
  final int available;
  final gaps = <_Gap>[];
  final blocks = <StudyCalendarBlock>[];
  final issues = <StudyCalendarIssue>[];
  final content = <_Content>{};
  int usedMinutes = 0;

  int get free => available - usedMinutes;

  void issue(
    CalendarIssueKind kind, {
    String? subject,
    StudyActivity? activity,
    int? minutes,
    StudyCalendarBlock? block,
  }) {
    issues.add((
      kind: kind,
      subjectKey: subject ?? block?.subjectKey,
      activity: activity ?? block?.activity,
      minutes: minutes,
      block: block,
    ));
  }

  bool place(_Content item, int minutes) {
    if (content.contains(item)) return false;
    final index = gaps.indexWhere((gap) => gap.end - gap.start >= minutes);
    if (index < 0) return false;
    final gap = gaps[index];
    final (subject, activity, topic, id) = item;
    final block = StudyCalendarBlock(
      date: date,
      startMinute: gap.start,
      minutes: minutes,
      subjectKey: subject,
      activity: activity,
      topic: topic,
      contentId: id,
    );
    if (block.endMinute == gap.end) {
      gaps.removeAt(index);
    } else {
      gaps[index] = (start: block.endMinute, end: gap.end);
    }
    blocks.add(block);
    content.add(item);
    usedMinutes += minutes;
    return true;
  }
}

int _take(List<_Gap> intervals, int start, int end) {
  var removed = 0;
  for (var i = intervals.length - 1; i >= 0; i--) {
    final interval = intervals[i];
    final left = max(start, interval.start);
    final right = min(end, interval.end);
    if (left >= right) continue;
    removed += right - left;
    intervals.replaceRange(i, i + 1, [
      if (interval.start < left) (start: interval.start, end: left),
      if (right < interval.end) (start: right, end: interval.end),
    ]);
  }
  return removed;
}

void _reserveSpecials(
  _DayPlan plan,
  List<String> order,
  Map<String, StudyInventory> inventory,
  Goal goal,
  Set<StudyActivity> reserved,
) {
  for (final activity in [
    StudyActivity.mockExam,
    if (goal.essay == true) StudyActivity.essay,
  ]) {
    if (reserved.contains(activity)) continue;
    var missingDuration = false;
    int? shortest;
    for (final subject in order) {
      final source = inventory[subject];
      if (source == null) continue;
      final List<({String? topic, String? id, int minutes})> options =
          activity == StudyActivity.mockExam
          ? [
              for (final exam in source.mockExams.entries)
                (
                  topic: null,
                  id: exam.key,
                  minutes: exam.value ?? goal.durationMinutes ?? 0,
                ),
            ]
          : [
              for (final topic in source.topics[activity] ?? const <String?>[])
                if (topic != null)
                  (topic: topic, id: null, minutes: source.essayMinutes),
            ];
      for (final option in options) {
        if (option.minutes <= 0) {
          missingDuration = true;
          continue;
        }
        shortest = min(shortest ?? option.minutes, option.minutes);
        if (plan.place((
          subject,
          activity,
          option.topic,
          option.id,
        ), option.minutes)) {
          reserved.add(activity);
          break;
        }
      }
      if (reserved.contains(activity)) break;
    }
    if (!reserved.contains(activity)) {
      plan.issue(
        shortest != null
            ? CalendarIssueKind.insufficientTime
            : missingDuration
            ? CalendarIssueKind.missingDuration
            : CalendarIssueKind.missingContent,
        activity: activity,
        minutes: shortest,
      );
    }
  }
}

typedef _Task = (
  String subject,
  StudyActivity activity,
  List<String?> topics,
  int minutes,
  bool hasContent,
);

void _scheduleSubjects(
  _DayPlan plan,
  List<String> order,
  Map<String, StudyInventory> inventory,
  Goal goal,
  StudyStrategy strategy,
  bool reviewOnly,
  Map<(String, StudyActivity), int> offsets,
) {
  if (plan.free == 0) return;
  final weights = [
    for (final subject in order) (inventory[subject]?.weight ?? 1).toDouble(),
  ];
  final largest = weights.reduce(max);
  final scaled = [for (final weight in weights) weight / largest];
  final total = scaled.reduce((a, b) => a + b);
  final shares = [for (final weight in scaled) plan.free * (weight / total)];
  final minutes = [for (final share in shares) share.floor()];
  final remainder =
      plan.free - minutes.fold<int>(0, (sum, value) => sum + value);
  final ranked = List.generate(order.length, (i) => i)
    ..sort((a, b) {
      final comparison = (shares[b] - minutes[b]).compareTo(
        shares[a] - minutes[a],
      );
      return comparison == 0 ? a.compareTo(b) : comparison;
    });
  for (final index in ranked.take(remainder)) {
    minutes[index]++;
  }

  final tasks = <List<_Task>>[];
  for (var i = 0; i < order.length; i++) {
    if (minutes[i] == 0) continue;
    final subject = order[i];
    final source = inventory[subject];
    List<String?> eligible(StudyActivity activity, Iterable<String?>? topics) {
      final values = (topics ?? const <String?>[]).toSet().toList();
      if (values.isEmpty) return [];
      final start = (offsets[(subject, activity)] ?? 0) % values.length;
      return [
        for (final topic in values.skip(start).followedBy(values.take(start)))
          if (!plan.content.contains((
            subject,
            activity,
            topic,
            source?.contentKeys[(activity, topic)],
          )))
            topic,
      ];
    }

    final theory = eligible(
      StudyActivity.theory,
      source?.topics[StudyActivity.theory],
    );
    final questions = eligible(
      StudyActivity.questions,
      source?.topics[StudyActivity.questions],
    );
    final reviewTopics = <String?>[
      ...?source?.topics[StudyActivity.review],
      if (strategy.spacedReview) ...?source?.spacedReviewTopics,
    ];
    final review = eligible(StudyActivity.review, reviewTopics);
    final cardTopics = strategy.spacedReview || reviewOnly
        ? source?.topics[StudyActivity.flashcards]
        : null;
    final cards = eligible(StudyActivity.flashcards, cardTopics);
    final split = allocateStudy(
      minutes: minutes[i],
      level: goal.levels[subject]!,
      strategy: strategy,
      hasQuestions: questions.isNotEmpty,
      hasReview: review.isNotEmpty || cards.isNotEmpty,
      reviewOnly: reviewOnly,
    );
    if (!reviewOnly &&
        (source?.topics[StudyActivity.questions]?.isEmpty ?? true)) {
      plan.issue(
        CalendarIssueKind.missingContent,
        subject: subject,
        activity: StudyActivity.questions,
      );
    }
    if (review.isEmpty && cards.isEmpty) {
      final hasReviewContent =
          reviewTopics.isNotEmpty || (cardTopics?.isNotEmpty ?? false);
      plan.issue(
        hasReviewContent
            ? CalendarIssueKind.alreadyReserved
            : CalendarIssueKind.missingContent,
        subject: subject,
        activity: StudyActivity.review,
        minutes: reviewOnly ? minutes[i] : null,
      );
    }
    final cardMinutes = cards.isEmpty
        ? 0
        : review.isEmpty
        ? split.review
        : split.review ~/ 2;
    tasks.add([
      if (split.theory > 0)
        (
          subject,
          StudyActivity.theory,
          theory,
          split.theory,
          source?.topics[StudyActivity.theory]?.isNotEmpty ?? false,
        ),
      if (split.questions > 0)
        (subject, StudyActivity.questions, questions, split.questions, true),
      if (split.review > cardMinutes)
        (
          subject,
          StudyActivity.review,
          review,
          split.review - cardMinutes,
          true,
        ),
      if (cardMinutes > 0)
        (subject, StudyActivity.flashcards, cards, cardMinutes, true),
    ]);
  }

  void place(_Task task) {
    final (subject, activity, topics, duration, hasContent) = task;
    var remaining = duration;
    for (final topic in topics) {
      final largestGap = plan.gaps.fold(
        0,
        (size, gap) => max(size, gap.end - gap.start),
      );
      final length = min(remaining, largestGap);
      if (length == 0) break;
      if (plan.place((
        subject,
        activity,
        topic,
        inventory[subject]?.contentKeys[(activity, topic)],
      ), length)) {
        remaining -= length;
      }
    }
    if (remaining > 0) {
      plan.issue(
        topics.isNotEmpty
            ? CalendarIssueKind.insufficientTime
            : hasContent
            ? CalendarIssueKind.alreadyReserved
            : CalendarIssueKind.missingContent,
        subject: subject,
        activity: activity,
        minutes: remaining,
      );
    }
  }

  if (strategy.interleave) {
    for (var i = 0; i < StudyActivity.values.length; i++) {
      for (final subjectTasks in tasks) {
        if (i < subjectTasks.length) place(subjectTasks[i]);
      }
    }
  } else {
    for (final task in tasks.expand((subjectTasks) => subjectTasks)) {
      place(task);
    }
  }
}
