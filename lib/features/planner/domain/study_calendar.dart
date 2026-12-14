import 'dart:math' show max, min;

import '../../goal/domain/goal.dart';
import 'study_activity.dart';
import 'study_method.dart';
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
    this.examShare,
    this.minimumCorrect,
    this.attempted = 0,
    this.correct = 0,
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
    if (examShare != null && !(examShare! > 0 && examShare! <= 1)) {
      throw ArgumentError.value(examShare, 'examShare');
    }
    if ((minimumCorrect ?? 1) <= 0 || correct < 0 || correct > attempted) {
      throw ArgumentError('Dados da matéria inválidos.');
    }
    if (this.topics.values.expand((values) => values).any(_blank) ||
        this.spacedReviewTopics.any(_blank) ||
        this.mockExams.entries.any(
          (entry) =>
              _blank(entry.key) || (entry.value != null && entry.value! <= 0),
        )) {
      throw ArgumentError('Acervo de estudo inválido.');
    }
  }

  /// Peso relativo da matéria entre as demais.
  final num weight;

  /// Parte das questões da prova, quando o concurso informa. Só para exibir.
  final double? examShare;

  /// Acertos mínimos eliminatórios. Nulo quando não há ou não se sabe.
  final int? minimumCorrect;

  /// Respostas registradas na matéria, para estimar o domínio.
  final int attempted, correct;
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
    this.reason,
  }) : date = _civil(date) {
    RangeError.checkValueInInterval(startMinute, 0, 1439, 'startMinute');
    RangeError.checkValueInInterval(minutes, 1, 1440, 'minutes');
    if (subjectKey.trim().isEmpty ||
        _blank(topic) ||
        _blank(contentId) ||
        _blank(reason)) {
      throw ArgumentError('Identificação do bloco inválida.');
    }
  }

  final DateTime date;
  final int startMinute, minutes;
  final String subjectKey;
  final StudyActivity activity;
  final String? topic, contentId;
  final CalendarBlockState state;

  /// Por que o bloco entrou no plano. Nulo em planos antigos ou importados.
  final String? reason;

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

  /// O tempo informado passa do teto diário. Ver [dailyCapMessage].
  dailyCap,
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
/// No ciclo, [cursor] desempata a ordem das matérias de [Goal.levels].
///
/// Cada dia recebe poucas matérias, conforme o tempo, com um bloco por matéria
/// e revisões curtas. A frequência segue peso e domínio; [history] traz blocos
/// de dias anteriores para alternar matérias e assuntos entre semanas.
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
  Iterable<StudyCalendarBlock> history = const [],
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

  int availableOn(DateTime date) => pauses.contains(date)
      ? 0
      : profile.availableOn(date, examDate: goal.examDate);
  var weekBudget = 0;
  for (
    var date = start;
    date.isBefore(end);
    date = date.add(const Duration(days: 1))
  ) {
    weekBudget += studyBudget(availableOn(date));
  }
  final week = _Week(
    goal,
    profile.strategy,
    inventory,
    reviewOnly,
    start,
    weekBudget,
    history.where((block) => block.date.isBefore(start)),
  );

  var next = cycling
      ? (subjects.isEmpty ? 0 : cursor % subjects.length)
      : cursor;
  final result = <StudyCalendarDay>[];
  for (
    var date = start;
    date.isBefore(end);
    date = date.add(const Duration(days: 1))
  ) {
    final plan = _DayPlan(
      date,
      availableOn(date),
      byDate[date]?.values ?? const [],
    );
    for (final block in plan.blocks) {
      if (!goal.levels.containsKey(block.subjectKey)) {
        plan.issue(CalendarIssueKind.unknownSubject, block: block);
      }
    }
    if (plan.available > maxDailyStudy) {
      plan.issue(
        CalendarIssueKind.dailyCap,
        minutes: plan.available - maxDailyStudy,
      );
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
        final first = week.schedule(plan, order);
        if (cycling && first != null) {
          next = (subjects.indexOf(first) + 1) % subjects.length;
        }
      }
    }
    week.record(date, plan.blocks);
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

  int get largestGap =>
      gaps.fold(0, (size, gap) => max(size, gap.end - gap.start));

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

  bool place(_Content item, int minutes, String reason) {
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
      reason: reason,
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
        if (plan.usedMinutes + option.minutes <= maxDailyStudy &&
            plan.place(
              (subject, activity, option.topic, option.id),
              option.minutes,
              activity == StudyActivity.mockExam ? mockExamReason : essayReason,
            )) {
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

typedef _Review = (String subject, StudyActivity activity, String? topic);
typedef _Main = ({String subject, int minutes, String reason});

/// Memória da semana: o que já apareceu, quanto tempo cada matéria recebeu e
/// a proporção entre teoria e questões.
final class _Week {
  _Week(
    this.goal,
    this.strategy,
    this.inventory,
    this.reviewOnly,
    this.start,
    this.budget,
    Iterable<StudyCalendarBlock> history,
  ) {
    for (final entry in goal.levels.entries) {
      final source = inventory[entry.key];
      mastery[entry.key] = subjectMastery(
        entry.value,
        source?.attempted ?? 0,
        source?.correct ?? 0,
      );
    }
    final weights = {
      for (final key in goal.levels.keys)
        key: (inventory[key]?.weight ?? 1).toDouble(),
    };
    final total = weights.values.fold(0.0, (a, b) => a + b);
    for (final key in goal.levels.keys) {
      weight[key] = weights[key]! / total;
      priority[key] = subjectPriority(weight[key]!, mastery[key]!);
    }
    if (priority.isNotEmpty) {
      // Matéria eliminatória nunca fica abaixo da prioridade média.
      final mean = priority.values.fold(0.0, (a, b) => a + b) / priority.length;
      for (final key in goal.levels.keys) {
        if (inventory[key]?.minimumCorrect != null) {
          priority[key] = max(priority[key]!, mean);
        }
      }
    }
    final past = history.toList()..sort((a, b) => a.date.compareTo(b.date));
    for (final block in past) {
      _countTopic(block);
      if (_isSpecial(block.activity)) continue;
      if (lastSeen[block.subjectKey] != block.date) {
        lastSeen[block.subjectKey] = block.date;
      }
    }
    if (past.isNotEmpty) {
      firstDay = past.first.date;
      recent = {
        for (final block in past)
          if (block.date == past.last.date) block.subjectKey,
      };
    } else {
      firstDay = start;
    }
  }

  final Goal goal;
  final StudyStrategy strategy;
  final Map<String, StudyInventory> inventory;
  final bool reviewOnly;
  final DateTime start;

  /// Minutos de estudo previstos para a janela inteira.
  final int budget;

  final mastery = <String, double>{};
  final weight = <String, double>{};
  final priority = <String, double>{};
  final lastSeen = <String, DateTime>{};
  final offsets = <(String, StudyActivity), int>{};
  final credit = <String, double>{};
  final minutesBySubject = <String, int>{};
  var recent = <String>{};
  late final DateTime firstDay;
  int theoryMinutes = 0, questionMinutes = 0;

  /// Distribui o dia e devolve a primeira matéria escolhida, para o ciclo.
  String? schedule(_DayPlan plan, List<String> order) {
    final date = plan.date;
    final exam = goal.examDate;
    final daysToExam = exam == null
        ? null
        : _civil(exam).difference(date).inDays;
    final lastDays = daysToExam != null && daysToExam <= 2;
    final dayBudget = studyBudget(plan.available);
    final remaining = max(0, dayBudget - plan.usedMinutes);

    for (final subject in order) {
      _reportMissing(plan, subject, remaining);
    }
    if (remaining == 0) return null;

    final reserved = <String, int>{};
    for (final block in plan.blocks) {
      if (block.state == CalendarBlockState.planned ||
          _isSpecial(block.activity)) {
        continue;
      }
      reserved.update(
        block.subjectKey,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
    }
    final studied = [
      for (final entry in reserved.entries)
        if (entry.value >= minSubjectBlock) entry.key,
    ];

    final reviewPool = [
      for (final subject in order)
        if (_reviewItems(plan, subject).isNotEmpty) subject,
    ];
    if (reviewOnly) {
      final picked = _rank(
        reviewPool,
        date,
        daysToExam,
        subjectsPerDay(plan.available, remaining),
      );
      final items = _reviews(plan, picked, remaining, remaining);
      for (final (item, minutes) in items) {
        _putReview(plan, item, minutes);
      }
      return picked.firstOrNull;
    }

    var mainPool = [
      for (final subject in order)
        if (_hasMain(plan, subject, lastDays) &&
            maxSubjectPerDay - (reserved[subject] ?? 0) >= minSubjectBlock)
          subject,
    ];
    if (daysToExam != null && daysToExam <= finalStretchDays) {
      // Na reta final não vale abrir matéria fraca que quase não pontua.
      final kept = [
        for (final subject in mainPool)
          if (!(mastery[subject]! < 0.4 &&
              weight[subject]! < 0.8 / goal.levels.length &&
              inventory[subject]?.minimumCorrect == null))
            subject,
      ];
      if (kept.isNotEmpty) mainPool = kept;
    }
    final fresh = [
      for (final subject in mainPool)
        if (!studied.contains(subject)) subject,
    ];
    if (fresh.isNotEmpty) mainPool = fresh;

    final average = goal.levels.isEmpty
        ? 0.0
        : mastery.values.fold(0.0, (a, b) => a + b) / mastery.length;
    final mix = activityMix(
      focus: strategy.focus,
      daysToExam: daysToExam,
      mastery: average,
    );
    var reviewTarget = 0;
    final ceiling = dayBudget * 30 ~/ 100;
    if (remaining < minSubjectBlock) {
      reviewTarget = remaining;
    } else if (ceiling >= minReviewBlock &&
        remaining - minSubjectBlock >= minReviewBlock) {
      reviewTarget = min(
        max(minReviewBlock, (dayBudget * mix.review / 100).round()),
        min(ceiling, remaining - minSubjectBlock),
      );
      // A revisão não tira uma matéria do dia quando dá para encolher.
      final wanted = min(
        subjectsPerDay(plan.available, remaining) - studied.length,
        mainPool.length,
      );
      final room = remaining - wanted * minSubjectBlock;
      if (wanted > 0 && room >= minReviewBlock) {
        reviewTarget = min(reviewTarget, room);
      }
    }

    final forMain = remaining - reviewTarget;
    final count = max(
      0,
      min(
        subjectsPerDay(plan.available, forMain) - studied.length,
        forMain ~/ minSubjectBlock,
      ),
    );
    final picked = _rank(mainPool, date, daysToExam, count);
    var daySubjects = [...picked, ...studied.where((s) => !picked.contains(s))];
    if (daySubjects.isEmpty) {
      daySubjects = _rank(
        reviewPool,
        date,
        daysToExam,
        subjectsPerDay(plan.available, forMain),
      );
    }
    final reviews = _reviews(plan, daySubjects, reviewTarget, remaining);

    final mains = _mains(
      plan,
      picked,
      remaining - reviews.fold(0, (sum, review) => sum + review.$2),
      reviews,
      reserved,
      daysToExam,
    );
    _place(plan, mains, reviews, mix, lastDays);

    if (plan.blocks.isEmpty && (mainPool.isNotEmpty || reviewPool.isNotEmpty)) {
      plan.issue(CalendarIssueKind.insufficientTime, minutes: remaining);
    }
    return picked.firstOrNull ?? daySubjects.firstOrNull;
  }

  void record(DateTime date, List<StudyCalendarBlock> blocks) {
    final today = <String>{};
    for (final block in blocks) {
      _countTopic(block);
      if (_isSpecial(block.activity)) continue;
      today.add(block.subjectKey);
      lastSeen[block.subjectKey] = date;
      minutesBySubject.update(
        block.subjectKey,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
      if (block.state != CalendarBlockState.planned) {
        if (block.activity == StudyActivity.theory) {
          theoryMinutes += block.minutes;
        } else if (block.activity == StudyActivity.questions) {
          questionMinutes += block.minutes;
        }
      }
    }
    if (today.isNotEmpty) recent = today;
  }

  void _countTopic(StudyCalendarBlock block) {
    final key = (block.subjectKey, block.activity);
    offsets[key] = (offsets[key] ?? 0) + 1;
  }

  /// Escolhe [count] matérias: as que cabem no teto semanal, as paradas há
  /// tempo demais, as que não caíram no dia anterior e, então, o rodízio por
  /// prioridade. Empates seguem a ordem recebida.
  List<String> _rank(
    List<String> pool,
    DateTime date,
    int? daysToExam,
    int count,
  ) {
    if (count <= 0 || pool.isEmpty) return [];
    final shares = cappedShares({
      for (final subject in pool) subject: priority[subject]!,
    });
    for (final subject in pool) {
      credit[subject] = (credit[subject] ?? 0) + shares[subject]! * count;
    }
    final cap = weeklyCap(goal.levels.length) * budget;
    final gap = maxIdleDays(daysToExam);
    int idle(String subject) => date
        .difference(
          lastSeen[subject] ?? firstDay.subtract(const Duration(days: 1)),
        )
        .inDays;
    // Entre as atrasadas, a parada há mais tempo passa na frente.
    int overdue(String subject) => idle(subject) >= gap ? idle(subject) : 0;
    int flag(bool value) => value ? 1 : 0;
    final ranked = pool.indexed.toList()
      ..sort((a, b) {
        final x = a.$2, y = b.$2;
        var order = flag((minutesBySubject[x] ?? 0) >= cap)
            .compareTo(flag((minutesBySubject[y] ?? 0) >= cap));
        if (order == 0) order = overdue(y).compareTo(overdue(x));
        if (order == 0) {
          order = flag(recent.contains(x)).compareTo(flag(recent.contains(y)));
        }
        if (order == 0 && (credit[x]! - credit[y]!).abs() > 1e-9) {
          order = credit[y]!.compareTo(credit[x]!);
        }
        if (order == 0 && (priority[x]! - priority[y]!).abs() > 1e-9) {
          order = priority[y]!.compareTo(priority[x]!);
        }
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    final picked = [for (final entry in ranked.take(count)) entry.$2];
    for (final subject in picked) {
      credit[subject] = credit[subject]! - 1;
    }
    return picked;
  }

  /// Tópicos ainda não reservados hoje, girando a cada uso.
  List<String?> _eligible(
    _DayPlan plan,
    String subject,
    StudyActivity activity,
    Iterable<String?>? topics,
  ) {
    final values = (topics ?? const <String?>[]).toSet().toList();
    if (values.isEmpty) return const [];
    final from = (offsets[(subject, activity)] ?? 0) % values.length;
    return [
      for (final topic in values.skip(from).followedBy(values.take(from)))
        if (!plan.content.contains((
          subject,
          activity,
          topic,
          inventory[subject]?.contentKeys[(activity, topic)],
        )))
          topic,
    ];
  }

  List<String?> _topics(
    _DayPlan plan,
    String subject,
    StudyActivity activity,
  ) => _eligible(plan, subject, activity, inventory[subject]?.topics[activity]);

  List<String?> _reviewSource(String subject) => [
    ...?inventory[subject]?.topics[StudyActivity.review],
    if (strategy.spacedReview) ...?inventory[subject]?.spacedReviewTopics,
  ];

  List<String?>? _cardSource(String subject) =>
      strategy.spacedReview || reviewOnly
      ? inventory[subject]?.topics[StudyActivity.flashcards]
      : null;

  /// Revisões e cartões disponíveis, começando pelo tipo menos usado.
  List<_Review> _reviewItems(_DayPlan plan, String subject) {
    final review = _eligible(
      plan,
      subject,
      StudyActivity.review,
      _reviewSource(subject),
    );
    final cards = _eligible(
      plan,
      subject,
      StudyActivity.flashcards,
      _cardSource(subject),
    );
    final items = <_Review>[
      if (review.isNotEmpty) (subject, StudyActivity.review, review.first),
      if (cards.isNotEmpty) (subject, StudyActivity.flashcards, cards.first),
    ];
    if (items.length == 2 &&
        (offsets[(subject, StudyActivity.flashcards)] ?? 0) <
            (offsets[(subject, StudyActivity.review)] ?? 0)) {
      return items.reversed.toList();
    }
    return items;
  }

  /// Blocos curtos que somam até [target], um por matéria antes de repetir.
  List<(_Review, int)> _reviews(
    _DayPlan plan,
    List<String> subjects,
    int target,
    int remaining,
  ) {
    if (target < minReviewBlock) return const [];
    final queues = [for (final s in subjects) _reviewItems(plan, s)];
    final items = [
      for (var i = 0; i < 2; i++)
        for (final queue in queues)
          if (i < queue.length) queue[i],
    ];
    final count = min(
      min(items.length, (target / maxReviewBlock).ceil()),
      remaining ~/ minReviewBlock,
    );
    if (count == 0) return const [];
    final minutes = (target ~/ count).clamp(minReviewBlock, maxReviewBlock);
    return [for (final item in items.take(count)) (item, minutes)];
  }

  bool _hasMain(_DayPlan plan, String subject, bool lastDays) =>
      _topics(plan, subject, StudyActivity.questions).isNotEmpty ||
      !lastDays && _topics(plan, subject, StudyActivity.theory).isNotEmpty;

  /// Um bloco por matéria, do maior para o menor.
  List<_Main> _mains(
    _DayPlan plan,
    List<String> picked,
    int minutes,
    List<(_Review, int)> reviews,
    Map<String, int> reserved,
    int? daysToExam,
  ) {
    if (picked.isEmpty || minutes < minSubjectBlock) return const [];
    final caps = <String, int>{};
    for (final subject in picked) {
      final reviewed = reviews
          .where((review) => review.$1.$1 == subject)
          .fold(0, (sum, review) => sum + review.$2);
      var cap = maxSubjectPerDay - (reserved[subject] ?? 0) - reviewed;
      // Acima de um bloco contínuo, precisa de outro conteúdo e de algo entre
      // as duas partes.
      final splittable =
          (picked.length > 1 || reviews.isNotEmpty) &&
          _topics(plan, subject, StudyActivity.theory).length +
                  _topics(plan, subject, StudyActivity.questions).length >
              1;
      if (!splittable) cap = min(cap, maxBlock);
      if (picked.length >= 4) {
        cap = min(
          cap,
          max(minSubjectBlock, (minutes * weeklyCap(picked.length)).ceil()),
        );
      }
      caps[subject] = max(minSubjectBlock, cap);
    }
    final split = splitMinutes(minutes, {
      for (final subject in picked) subject: priority[subject]!,
    }, caps);
    final mains = [
      for (final subject in picked)
        (
          subject: subject,
          minutes: split[subject]!,
          reason: subjectReason(
            level: goal.levels[subject]!,
            mastery: mastery[subject]!,
            attempted: inventory[subject]?.attempted ?? 0,
            correct: inventory[subject]?.correct ?? 0,
            examShare: inventory[subject]?.examShare,
            eliminatory: inventory[subject]?.minimumCorrect != null,
            idleDays: lastSeen[subject] == null
                ? null
                : plan.date.difference(lastSeen[subject]!).inDays,
            daysToExam: daysToExam,
          ),
        ),
    ];
    return mains..sort((a, b) => b.minutes.compareTo(a.minutes));
  }

  /// Revisão abre o dia; com intercalação, as demais separam as matérias. A
  /// segunda parte de um bloco longo fica no fim.
  void _place(
    _DayPlan plan,
    List<_Main> mains,
    List<(_Review, int)> reviews,
    ActivityMix mix,
    bool lastDays,
  ) {
    final waiting = [...reviews];
    void review() {
      if (waiting.isEmpty) return;
      final (item, minutes) = waiting.removeAt(0);
      _putReview(plan, item, minutes);
    }

    // Guarda uma revisão para separar as partes quando só há uma matéria.
    final alone = mains.length == 1 && mains.single.minutes > maxBlock;
    if (!strategy.interleave) {
      while (waiting.length > (alone ? 1 : 0)) {
        review();
      }
    }
    final halves = <(_Main, StudyActivity)>[];
    for (final main in mains) {
      if (waiting.length > (alone ? 1 : 0)) review();
      final long = main.minutes > maxBlock;
      final length = long ? (main.minutes + 1) ~/ 2 : main.minutes;
      final activity = _putMain(plan, main, length, mix, lastDays);
      if (long && activity != null) halves.add((main, activity));
    }
    if (alone) review();
    for (final (main, first) in halves) {
      _putMain(plan, main, main.minutes ~/ 2, mix, lastDays, avoid: first);
    }
    while (waiting.isNotEmpty) {
      review();
    }
  }

  void _putReview(_DayPlan plan, _Review item, int minutes) {
    final (subject, activity, topic) = item;
    _put(
      plan,
      subject,
      activity,
      topic,
      minutes,
      minReviewBlock,
      activity == StudyActivity.flashcards ? flashcardReason : reviewReason,
    );
  }

  /// Escolhe teoria ou questões para aproximar a proporção da semana.
  StudyActivity? _putMain(
    _DayPlan plan,
    _Main main,
    int minutes,
    ActivityMix mix,
    bool lastDays, {
    StudyActivity? avoid,
  }) {
    final subject = main.subject;
    final theory = lastDays
        ? const <String?>[]
        : _topics(plan, subject, StudyActivity.theory);
    final questions = _topics(plan, subject, StudyActivity.questions);
    final StudyActivity activity;
    if (theory.isEmpty && questions.isEmpty) return null;
    if (theory.isEmpty) {
      activity = StudyActivity.questions;
    } else if (questions.isEmpty) {
      activity = StudyActivity.theory;
    } else if (avoid != null) {
      activity = avoid == StudyActivity.theory
          ? StudyActivity.questions
          : StudyActivity.theory;
    } else if (strategy.focus == StudyFocus.finalReview) {
      activity = StudyActivity.questions;
    } else {
      final share = mix.theory / (mix.theory + mix.questions);
      final total = theoryMinutes + questionMinutes + minutes;
      final theoryGap =
          share * total - theoryMinutes + (0.55 - mastery[subject]!) * minutes;
      activity = theoryGap > (1 - share) * total - questionMinutes
          ? StudyActivity.theory
          : StudyActivity.questions;
    }
    final placed = _put(
      plan,
      subject,
      activity,
      (activity == StudyActivity.theory ? theory : questions).first,
      minutes,
      minSubjectBlock,
      main.reason,
    );
    if (placed == null) return null;
    if (activity == StudyActivity.theory) {
      theoryMinutes += placed;
    } else {
      questionMinutes += placed;
    }
    return activity;
  }

  /// Coloca o bloco, encurtando até [minimum] se as reservas fragmentaram o
  /// dia. Devolve os minutos usados.
  int? _put(
    _DayPlan plan,
    String subject,
    StudyActivity activity,
    String? topic,
    int minutes,
    int minimum,
    String reason,
  ) {
    final length = min(minutes, plan.largestGap);
    if (length < minimum) {
      plan.issue(
        CalendarIssueKind.insufficientTime,
        subject: subject,
        activity: activity,
        minutes: minutes,
      );
      return null;
    }
    final id = inventory[subject]?.contentKeys[(activity, topic)];
    return plan.place((subject, activity, topic, id), length, reason)
        ? length
        : null;
  }

  void _reportMissing(_DayPlan plan, String subject, int remaining) {
    final source = inventory[subject];
    if (!reviewOnly) {
      if (source?.topics[StudyActivity.questions]?.isEmpty ?? true) {
        plan.issue(
          CalendarIssueKind.missingContent,
          subject: subject,
          activity: StudyActivity.questions,
        );
        if (source?.topics[StudyActivity.theory]?.isEmpty ?? true) {
          plan.issue(
            CalendarIssueKind.missingContent,
            subject: subject,
            activity: StudyActivity.theory,
          );
        }
      }
    }
    if (_reviewItems(plan, subject).isEmpty) {
      final hasContent =
          _reviewSource(subject).isNotEmpty ||
          (_cardSource(subject)?.isNotEmpty ?? false);
      plan.issue(
        hasContent
            ? CalendarIssueKind.alreadyReserved
            : CalendarIssueKind.missingContent,
        subject: subject,
        activity: StudyActivity.review,
        minutes: reviewOnly ? remaining : null,
      );
    }
  }
}

bool _isSpecial(StudyActivity activity) =>
    activity == StudyActivity.mockExam || activity == StudyActivity.essay;
