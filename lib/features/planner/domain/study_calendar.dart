import 'dart:math' show max, min;

import '../../catalog/domain/exam_catalog.dart' show fold;
import '../../goal/domain/goal.dart';
import 'plan_audit.dart';
import 'study_activity.dart';
import 'study_allocation.dart';
import 'study_method.dart';
import 'study_profile.dart';
import 'study_regime.dart';
import 'subject_kind.dart';

export 'subject_kind.dart';

part 'study_scheduler.dart';
part 'study_search.dart';

/// Parte (bloco) da prova em que a matéria cai; o mínimo vale para ela toda.
typedef ExamPart = ({
  String name,
  int? questions,
  double? share,
  int? minimum,
  double? ratio,
});

/// Resultado de uma matéria no diagnóstico ou no último simulado.
typedef SubjectAssessment = ({
  bool diagnostic,
  int attempted,
  int correct,
  Map<String, (int, int)> topics,
});

/// Chave dos blocos que são da prova toda (simulado, correção e redação) e
/// não de uma matéria de [Goal.levels].
const wholeExamKey = 'exam:all';

/// Tópico que distingue o simulado curto de partida do simulado completo.
const diagnosticTopic = 'Diagnóstico';

/// Tópico do simulado curto da reta de emergência.
const miniMockTopic = 'Mini-simulado';

/// Tópico que distingue a refação dos erros da primeira correção do simulado.
const mockRetryTopic = 'Erros e chutes';

/// Parcial cronometrado da emergência e simulado só com a prova objetiva.
const partialTopic = 'Parcial';
const objectiveTopic = 'Prova objetiva';

/// Outros blocos da prova toda.
const notebookTopic = 'Caderno de erros';
const wildcardTopic = 'Reforço';
const skeletonTopic = 'Esqueleto';
const logisticsTopic = 'Logística';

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
    this.essayMinutes = maxEssayBlock,
    this.examShare,
    this.shareEstimated = false,
    this.essayShare,
    Iterable<String> studiedTopics = const [],
    this.minimumCorrect,
    this.minimumRatio,
    this.attempted = 0,
    this.correct = 0,
    this.name,
    this.kind,
    Map<String, SubjectKind> topicKinds = const {},
    Map<String, TopicIncidence> incidence = const {},
    this.part,
    Map<String, (int, int)> topicResults = const {},
    this.assessment,
    Set<String> newsThemes = const {},
  }) : topicKinds = Map.unmodifiable(topicKinds),
       incidence = Map.unmodifiable(incidence),
       topicResults = Map.unmodifiable(topicResults),
       newsThemes = Set.unmodifiable(newsThemes),
       contentKeys = Map.unmodifiable(contentKeys),
       topics = Map.unmodifiable(
         topics.map(
           (activity, values) =>
               MapEntry(activity, List<String?>.unmodifiable(values)),
         ),
       ),
       spacedReviewTopics = List.unmodifiable(spacedReviewTopics),
       studiedTopics = List.unmodifiable(studiedTopics),
       mockExams = Map.unmodifiable(mockExams) {
    if (!weight.isFinite || weight <= 0) {
      throw ArgumentError.value(weight, 'weight');
    }
    RangeError.checkValueInInterval(essayMinutes, 1, 1440, 'essayMinutes');
    for (final share in [examShare, essayShare]) {
      if (share != null && !(share > 0 && share <= 1)) {
        throw ArgumentError.value(share, 'share');
      }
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

  /// Nome exibido nos motivos.
  final String? name;

  /// Tipo da matéria; nulo é inferido pela chave.
  final SubjectKind? kind;

  /// Tópicos que pedem um método diferente do da matéria.
  final Map<String, SubjectKind> topicKinds;

  /// Incidência por tópico na banca; sem dado, todos valem o mesmo.
  final Map<String, TopicIncidence> incidence;

  /// Parte da prova em que a matéria cai.
  final ExamPart? part;

  /// Tópico → (respostas, acertos). O acervo não guarda o tipo do erro.
  final Map<String, (int, int)> topicResults;

  /// Último diagnóstico ou simulado corrigido.
  final SubjectAssessment? assessment;

  /// Temas de redação de atualidades, para alternar com os da área.
  final Set<String> newsThemes;

  /// Peso relativo da matéria entre as demais.
  final num weight;

  /// Parte da matéria na nota, quando o concurso informa.
  final double? examShare;

  /// Se [examShare] é aproximado (o edital não separa por matéria).
  final bool shareEstimated;

  /// Parte da redação na nota; igual em todas as matérias do mesmo objetivo.
  final double? essayShare;

  /// Tópicos que o aluno já praticou fora do cronograma (respostas no banco).
  final List<String> studiedTopics;

  /// Acertos mínimos eliminatórios. Nulo quando não há ou não se sabe.
  final int? minimumCorrect;

  /// Parte das questões do bloco que [minimumCorrect] exige, quando se sabe.
  final double? minimumRatio;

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

  /// Tópico de matéria de peso que não cabe antes da reta final.
  uncoveredTopic,

  /// Temas de redação de menos: alguns vão se repetir antes da prova.
  fewEssayThemes,

  /// Poucos dias até a prova: plano de reta final. Ver [emergencyMessage].
  emergency,

  /// O conteúdo não cabe no tempo até a prova. `minutes` é o que falta ver e
  /// `available`, o tempo que existe. Ver [feasibilityMessage].
  contentDeficit,

  /// Critério da checagem final que o plano não conseguiu cumprir; `topic`
  /// traz a explicação.
  unmetGoal,
}

/// Ocorrência no dia. `minutes`, quando informado, mede o tempo afetado.
/// Em conflitos, `block` identifica a reserva preservada que causou a ocorrência.
typedef StudyCalendarIssue = ({
  CalendarIssueKind kind,
  String? subjectKey,
  StudyActivity? activity,
  int? minutes,
  StudyCalendarBlock? block,
  String? topic,
  int? available,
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
/// O tempo de cada matéria segue peso e domínio; um tópico só é revisado depois
/// de estudado. [history] traz os blocos de todos os dias anteriores: é dele que
/// saem os tópicos vistos, o último simulado e a redação a reescrever.
/// Passe apenas blocos concluídos ou fixados em [reservations], incluindo estudo
/// livre manual. Reservas repetidas no mesmo horário são preservadas uma vez.
/// [reviewOnly] restringe os novos blocos a revisão e cartões espaçados.
/// Simulados, correções e redação são da prova toda ([wholeExamKey]).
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
  }

  int availableOn(DateTime date) => pauses.contains(date)
      ? 0
      : profile.availableOn(date, examDate: goal.examDate);
  final dates = [for (var i = 0; i < days; i++) start.add(Duration(days: i))];
  final first = cycling
      ? (subjects.isEmpty ? 0 : cursor % subjects.length)
      : cursor;
  final past = history.where((block) => block.date.isBefore(start)).toList();

  _Draft draft(Map<String, double> boost) {
    final planner = _Planner(
      goal,
      profile.strategy,
      inventory,
      reviewOnly,
      dates,
      availableOn,
      (date) => cycling || (fixedWeekdays[date.weekday]?.isNotEmpty ?? false),
      past,
      boost: boost,
    )..paused = pauses.contains;
    planner.planEvents();
    var next = first;
    final plans = <_DayPlan>[];
    for (final date in dates) {
      final plan = _DayPlan(
        date,
        availableOn(date),
        byDate[date]?.values ?? const [],
      );
      plans.add(plan);
      for (final block in plan.blocks) {
        planner.record(block);
        if (block.subjectKey != wholeExamKey &&
            !goal.levels.containsKey(block.subjectKey)) {
          plan.issue(CalendarIssueKind.unknownSubject, block: block);
        }
      }
      final reserved = plan.blocks.length;
      if (plan.available > maxDailyStudy) {
        plan.issue(
          CalendarIssueKind.dailyCap,
          minutes: plan.available - maxDailyStudy,
        );
      }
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
      if (plan.available > 0 && plan.free > 0) {
        if (order.isEmpty) {
          plan.issue(CalendarIssueKind.noSubjects);
        } else {
          planner.schedule(plan, order);
          final opened = plan.blocks
              .skip(reserved)
              .where((b) => b.subjectKey != wholeExamKey)
              .firstOrNull;
          if (cycling && opened != null) {
            next = (subjects.indexOf(opened.subjectKey) + 1) % subjects.length;
          }
          for (final block in plan.blocks.skip(reserved)) {
            planner.recordStudy(block);
          }
        }
      } else if (plan.available == 0 && order.isNotEmpty) {
        planner._optional(plan, order);
      }
    }
    for (final (kind, activity, minutes) in planner.problems) {
      plans.firstOrNull?.issue(kind, activity: activity, minutes: minutes);
    }
    return (planner: planner, plans: plans, cursor: next);
  }

  var result = draft(const {});
  if (!reviewOnly && result.plans.isNotEmpty) {
    final (best, gaps) = _search(
      draft,
      (candidate, onViolations) => auditGaps(
        onViolations: onViolations,
        goal: goal,
        profile: profile,
        inventory: inventory,
        history: past,
        days: [
          for (final plan in candidate.plans)
            (date: plan.date, available: plan.available, blocks: plan.blocks),
        ],
      ),
    );
    result = best;
    result.planner.reportCoverage(result.plans.last);
    result.planner.reportLimits(result.plans.first);
    for (final gap in gaps) {
      // Coerência é checagem do gerador: quem estuda não tem o que fazer.
      if (gap.criterion == AuditCriterion.coherence) continue;
      result.plans.first.issue(CalendarIssueKind.unmetGoal, topic: gap.message);
    }
  }
  final plans = result.plans;

  return StudyCalendar._([
    for (final plan in plans)
      StudyCalendarDay._(
        plan.date,
        plan.available,
        plan.free,
        (plan.blocks.indexed.toList()..sort((a, b) {
              final start = a.$2.startMinute.compareTo(b.$2.startMinute);
              return start == 0 ? a.$1.compareTo(b.$1) : start;
            }))
            .map((entry) => entry.$2),
        plan.issues,
      ),
  ], result.cursor);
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
    String? topic,
    int? available,
  }) {
    issues.add((
      kind: kind,
      subjectKey: subject ?? block?.subjectKey,
      activity: activity ?? block?.activity,
      minutes: minutes,
      block: block,
      topic: topic,
      available: available,
    ));
  }

  /// Refaz um dia sem reservas com os blocos da busca local.
  void replace(List<(_Content, int, String)> items) {
    blocks.clear();
    content.clear();
    usedMinutes = 0;
    gaps
      ..clear()
      ..add((start: 0, end: available));
    for (final (item, minutes, reason) in items) {
      place(item, minutes, reason);
    }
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
