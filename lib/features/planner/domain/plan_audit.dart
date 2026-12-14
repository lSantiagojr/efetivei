/// Avaliador puro de um plano de várias semanas: regras duras e uma nota de 0 a
/// 100. A busca local do gerador usa a mesma nota. Pesos e tolerâncias ficam
/// aqui; alvos por atividade, em `study_regime.dart`; fatias por matéria, em
/// `study_allocation.dart`.
library;

import 'dart:math' show max, min;

import '../../catalog/domain/exam_catalog.dart' show fold;
import '../../goal/domain/goal.dart';
import 'study_activity.dart';
import 'study_allocation.dart';
import 'study_calendar.dart';
import 'study_method.dart';
import 'study_profile.dart';
import 'study_regime.dart';

enum AuditRule {
  overAvailable,
  badDuration,
  reviewBeforeStudy,
  tooManyActivities,
  subjectDailyCap,
  mockTooLate,
  emptyReason,
  idleEliminatory,
}

enum AuditPart {
  /// Fatia de cada matéria perto do alvo.
  shares,

  /// Tópicos vistos antes da reta final, ponderados pelo peso.
  coverage,

  /// Retomadas em 1–3 dias e, nas matérias que decidem, em 5–8.
  spacing,

  /// Não repetir tópico enquanto há tópico não visto.
  variety,

  /// Mistura de atividades perto do alvo do regime.
  mix,

  /// Uso do tempo disponível (85% a 92%).
  time,

  /// Simulados com correção e refação.
  mocks,

  /// Redações com temas inéditos e reescrita.
  essays,

  /// Matérias com risco de eliminação recebendo a parte delas.
  risk,
}

const auditWeights = <AuditPart, int>{
  AuditPart.shares: 20,
  AuditPart.coverage: 15,
  AuditPart.spacing: 15,
  AuditPart.variety: 10,
  AuditPart.mix: 15,
  AuditPart.time: 10,
  AuditPart.mocks: 5,
  AuditPart.essays: 5,
  AuditPart.risk: 5,
};

/// Desvio de fatias e de mistura que ainda vale 100, e o que zera a nota.
const _shareTolerance = 0.05, _mixTolerance = 0.06, _deviationRange = 0.30;

/// Uma redação com a reescrita, em média.
const _essayMinutes = 80;

/// Faixa ideal de uso do tempo disponível.
const _minUse = 0.85, _maxUse = 0.92;

/// Dias sem contato tolerados numa matéria eliminatória.
const _idleDays = 14;

typedef AuditDay = ({
  DateTime date,
  int available,
  List<StudyCalendarBlock> blocks,
});

typedef AuditViolation = ({AuditRule rule, DateTime date, String detail});

final class PlanAudit {
  PlanAudit._(
    this.violations,
    this.parts, {
    required this.missingRetakes,
    required this.repeats,
    required this.coreSeen,
  });

  final List<AuditViolation> violations;

  /// Só os componentes que se aplicam ao objetivo.
  final Map<AuditPart, double> parts;

  /// Tópicos sem a volta de 1 a 3 dias, havendo dia para ela.
  final int missingRetakes;

  /// Estudos repetidos fora de retomada enquanto havia tópico não visto.
  final int repeats;

  /// Tópicos vistos nas matérias que decidem a nota.
  final int coreSeen;

  double get score {
    var sum = 0.0, weight = 0;
    for (final MapEntry(:key, :value) in parts.entries) {
      sum += value * auditWeights[key]!;
      weight += auditWeights[key]!;
    }
    return weight == 0 ? 100 : sum / weight;
  }
}

/// O que o avaliador precisa saber do objetivo e do horizonte.
final class AuditContext {
  AuditContext({
    required this.goal,
    required this.profile,
    required Map<String, StudyInventory> inventory,
    required DateTime firstDay,
    required DateTime lastDay,
    required int Function(DateTime) availableOn,
    Map<String, StudyInventory> Function(DateTime weekStart)? inventoryAt,
    Map<String, double>? targets,
  }) : firstDay = _civil(firstDay),
       lastDay = _civil(lastDay) {
    final exam = goal.examDate == null ? null : _civil(goal.examDate!);
    examDate = exam;
    final preparation = exam?.difference(this.firstDay).inDays;
    regime = regimeFor(preparation);
    preparationDays = preparation;
    finalStart = preparation == null
        ? null
        : exam!.subtract(Duration(days: finalStretchFor(preparation)));
    info = subjectInfo(goal, inventory);
    topics = {for (final key in info.keys) key: topicKeys(inventory[key])};
    // Sem conteúdo não há como cobrar que a matéria apareça.
    studiable = {
      for (final key in info.keys)
        if ([
          StudyActivity.theory,
          StudyActivity.questions,
        ].any((a) => inventory[key]?.topics[a]?.isNotEmpty ?? false))
          key,
    };
    outside = {
      for (final key in info.keys)
        key: {
          for (final topic in inventory[key]?.studiedTopics ?? const <String>[])
            _fold(topic),
        },
    };
    manual = {
      for (final key in info.keys)
        key: {
          for (final topic
              in inventory[key]?.topics[StudyActivity.review] ??
                  const <String?>[])
            _fold(topic),
        },
    };
    // Em preparação curta a reta final é quase o plano todo: vale a véspera.
    final cutoff = preparation == null
        ? null
        : preparation <= finalStretchDays
        ? exam!.subtract(const Duration(days: 2))
        : finalStart;
    coverageCutoff = cutoff;
    var budgetBefore = 0, maxBudget = 0, maxAvailable = 0;
    var slotsPerWeek = 0, days = 0;
    final weekShares = <String, double>{}, weekDeficit = <String, double>{};
    final mix = List.filled(_Category.values.length, 0.0);
    var mixWeight = 0;
    var weekTotal = 0;
    for (
      var start = this.firstDay;
      !start.isAfter(this.lastDay);
      start = start.add(const Duration(days: 7))
    ) {
      var budget = 0;
      for (var i = 0; i < 7; i++) {
        final date = start.add(Duration(days: i));
        if (date.isAfter(this.lastDay)) break;
        final available = availableOn(date);
        if (available <= 0) continue;
        studyDays.add(_dayOf(date));
        days++;
        final day = studyBudget(available);
        final phase = targetMix(
          regime,
          closing: finalStart != null && !date.isBefore(finalStart!),
          focus: profile.strategy.focus,
        );
        for (final (index, value) in [
          phase.theory,
          phase.questions,
          phase.correction,
          phase.recall,
          phase.essay,
          phase.timed,
        ].indexed) {
          mix[index] += value * day / 100;
        }
        mixWeight += day;
        budget += day;
        maxBudget = max(maxBudget, day);
        maxAvailable = max(maxAvailable, available);
        slotsPerWeek += dayRules(available).subjects;
        if (cutoff == null || date.isBefore(cutoff)) budgetBefore += day;
      }
      if (targets != null || budget == 0) continue;
      final current = inventoryAt == null
          ? info
          : subjectInfo(goal, inventoryAt(start));
      final shares = weeklyShares(
        current,
        subjectMinutes(budget, essay: goal.essay == true),
        emergency: regime == StudyRegime.emergency,
        closing: finalStart != null && !start.isBefore(finalStart!),
      );
      for (final key in info.keys) {
        weekShares.update(
          key,
          (value) => value + shares[key]! * budget,
          ifAbsent: () => shares[key]! * budget,
        );
        weekDeficit.update(
          key,
          (value) => value + current[key]!.deficit * budget,
          ifAbsent: () => current[key]!.deficit * budget,
        );
      }
      weekTotal += budget;
    }
    mixTarget = [
      for (final value in mix) mixWeight == 0 ? 0 : value / mixWeight,
    ];
    this.targets =
        targets ??
        {
          for (final key in info.keys)
            key: weekTotal == 0 ? 0 : weekShares[key]! / weekTotal,
        };
    deficit = {
      for (final key in info.keys)
        key: weekTotal == 0
            ? info[key]!.deficit
            : weekDeficit[key]! / weekTotal,
    };
    studyMinutesBeforeCutoff = budgetBefore;

    // Limite que ainda dá para cumprir com poucos dias ou muitas matérias.
    final perWeek = days == 0
        ? 0.0
        : slotsPerWeek * 7 / max(7, this.lastDay.difference(firstDay).inDays);
    idleLimit = perWeek == 0
        ? null
        : max(_idleDays, (info.length * 14 / perWeek).ceil());

    final durations = {
      for (final key in info.keys) ...?inventory[key]?.mockExams,
    };
    final duration = durations.values.firstOrNull ?? goal.durationMinutes;
    mockDuration = durations.isEmpty || (duration ?? 0) <= 0 ? null : duration;
    final week = profile.dailyMinutes.fold(
      0,
      (sum, minutes) => sum + studyBudget(minutes),
    );
    mockFits =
        mockDuration != null &&
        mockDuration! <= maxAvailable &&
        mockDuration! * 5 <= week * 2;
    miniMockFits = maxBudget >= minMiniMock;
    themes = goal.essay == true
        ? {
            for (final key in info.keys)
              ...?inventory[key]?.topics[StudyActivity.essay],
          }.length
        : 0;
    essayFits = maxBudget >= minDeepBlock;
  }

  final Goal goal;
  final StudyProfile profile;
  final DateTime firstDay, lastDay;
  late final DateTime? examDate, finalStart, coverageCutoff;

  /// Só cobra presença de matéria que elimina e tem o que estudar.
  bool idles(String subject) =>
      info[subject]!.eliminatory && studiable.contains(subject);

  late final Set<String> studiable;
  late final int? preparationDays, mockDuration, idleLimit;
  late final StudyRegime regime;
  late final Map<String, SubjectInfo> info;
  late final Map<String, Set<String>> topics, outside, manual;
  late final Map<String, double> targets, deficit;
  late final int studyMinutesBeforeCutoff, themes;

  /// Alvo por atividade, na ordem de [_Category].
  late final List<double> mixTarget;
  late final bool mockFits, miniMockFits, essayFits;
  final studyDays = <int>{};
  late final int firstNumber = _dayOf(firstDay), lastNumber = _dayOf(lastDay);
  late final int? examNumber = examDate == null ? null : _dayOf(examDate!);
  final _folded = <String, String>{};

  String _fold(String? topic) =>
      topic == null ? '' : _folded[topic] ??= fold(topic);

  bool _studyBetween(int first, int from, int to) {
    for (var i = from; i <= to; i++) {
      if (studyDays.contains(first + i)) return true;
    }
    return false;
  }
}

typedef _TopicState = ({int? first, bool soon, bool later});

enum _Category { theory, questions, correction, recall, essay, timed }

/// Acumula o plano dia a dia, em ordem. Copiar é barato, para a busca testar
/// variações sem reler o histórico.
final class AuditLedger {
  AuditLedger(this.context) {
    for (final MapEntry(:key, value: topics) in context.outside.entries) {
      for (final topic in topics) {
        _topics[(key, topic)] = (first: null, soon: true, later: true);
        if (context.topics[key]!.contains(topic)) {
          _seen.update(key, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
  }

  AuditLedger._(AuditLedger other) : context = other.context {
    _topics.addAll(other._topics);
    _seen.addAll(other._seen);
    _covered.addAll(other._covered);
    _minutes.addAll(other._minutes);
    _contact.addAll(other._contact);
    _categories.setAll(0, other._categories);
    _used = other._used;
    _capacity = other._capacity;
    _studies = other._studies;
    _repeats = other._repeats;
    _mocks.addAll(other._mocks);
    _corrections.addAll(other._corrections);
    _retries.addAll(other._retries);
    _essays.addAll(other._essays);
    violations.addAll(other.violations);
  }

  AuditLedger copy() => AuditLedger._(this);

  final AuditContext context;
  final _topics = <(String, String), _TopicState>{};
  final _seen = <String, int>{};
  final _covered = <String, int>{};
  final _minutes = <String, int>{};
  final _contact = <String, int>{};
  final _categories = List.filled(_Category.values.length, 0);
  int _used = 0, _capacity = 0, _studies = 0, _repeats = 0;
  final _mocks = <(int, String?)>[];
  final _corrections = <int>[], _retries = <int>[];
  final _essays = <(String?, int)>[];
  final violations = <AuditViolation>[];

  void _break(AuditRule rule, DateTime date, String detail) =>
      violations.add((rule: rule, date: date, detail: detail));

  /// [counted] falso só guarda a memória (tópicos, contatos, simulados), sem
  /// entrar em fatias, mistura e uso do tempo.
  void add(
    DateTime date,
    int available,
    List<StudyCalendarBlock> blocks, {
    bool counted = true,
  }) {
    final day = _dayOf(date);
    final exam = context.examNumber;
    final left = exam == null ? null : exam - day;
    var planned = 0, others = 0, mains = 0, recalls = 0, total = 0;
    final daily = <String, int>{};
    final plannedSubjects = <String>{};
    for (final block in blocks) {
      final subject = block.subjectKey;
      final whole =
          subject == wholeExamKey ||
          block.activity == StudyActivity.mockExam ||
          block.activity == StudyActivity.essay;
      final recall =
          !whole &&
          (block.activity == StudyActivity.review ||
              block.activity == StudyActivity.flashcards);
      final category = switch (block.activity) {
        StudyActivity.mockExam => _Category.timed,
        StudyActivity.essay => _Category.essay,
        _ when whole => _Category.correction,
        _ when recall => _Category.recall,
        StudyActivity.questions => _Category.questions,
        _ => _Category.theory,
      };
      total += block.minutes;
      if (!whole) {
        daily.update(
          subject,
          (value) => value + block.minutes,
          ifAbsent: () => block.minutes,
        );
      }
      final generated = block.state == CalendarBlockState.planned;
      if (generated) {
        planned++;
        recall ? recalls++ : mains++;
        if (!whole) plannedSubjects.add(subject);
        _check(date, available, left, block, whole: whole, recall: recall);
      } else {
        others++;
      }
      if (counted) {
        _categories[category.index] += block.minutes;
      }
      switch (category) {
        case _Category.timed:
          _mocks.add((day, block.topic));
        case _Category.essay:
          _essays.add((block.topic, block.minutes));
        case _Category.correction:
          (block.topic == mockRetryTopic ? _retries : _corrections).add(day);
        case _Category.theory || _Category.questions || _Category.recall:
          _study(date, day, left, block, recall: recall, counted: counted);
      }
    }
    if (planned > 0) {
      final rules = dayRules(available);
      if (planned + others > rules.activities ||
          available <= 45 && (mains > 1 || mains == 1 && recalls > 1)) {
        _break(AuditRule.tooManyActivities, date, '$planned blocos');
      }
      for (final subject in plannedSubjects) {
        if (daily[subject]! > maxSubjectPerDay) {
          _break(AuditRule.subjectDailyCap, date, subject);
        }
      }
      if (total > available && others == 0) {
        _break(AuditRule.overAvailable, date, '$total de $available min');
      }
    }
    // A véspera tem teto próprio e não conta como tempo desperdiçado.
    if (counted && available > 0 && left != 1) {
      _capacity += min(available, maxDailyStudy);
      _used += total;
    }
  }

  void _check(
    DateTime date,
    int available,
    int? left,
    StudyCalendarBlock block, {
    required bool whole,
    required bool recall,
  }) {
    final minutes = block.minutes;
    final (low, high) = switch (block.activity) {
      StudyActivity.mockExam when block.topic == diagnosticTopic => (40, 120),
      StudyActivity.mockExam when block.topic == miniMockTopic => (
        minMiniMock,
        maxMiniMock,
      ),
      StudyActivity.mockExam => (minMiniMock, 1440),
      StudyActivity.essay => (15, maxEssayBlock),
      _ when whole && block.topic == mockRetryTopic => (
        minRetryBlock,
        maxCorrectionBlock,
      ),
      _ when whole => (minCorrectionBlock, maxCorrectionBlock),
      _ when recall => (minReviewBlock, maxReviewBlock),
      StudyActivity.questions => (minPracticeBlock, maxPracticeFor(available)),
      StudyActivity.theory => (minPracticeBlock, maxDeepBlock),
      _ => (1, 1440),
    };
    if (minutes % 5 != 0 || minutes < low || minutes > high) {
      _break(
        AuditRule.badDuration,
        date,
        '${block.subjectKey} ${block.activity.name} $minutes',
      );
    }
    if (block.endMinute > available) {
      _break(AuditRule.overAvailable, date, 'fim em ${block.endMinute}');
    }
    if (block.reason?.trim().isEmpty ?? true) {
      _break(AuditRule.emptyReason, date, block.subjectKey);
    }
    if (block.activity == StudyActivity.mockExam && left != null && left <= 2) {
      _break(AuditRule.mockTooLate, date, 'a $left dias da prova');
    }
  }

  void _study(
    DateTime date,
    int day,
    int? left,
    StudyCalendarBlock block, {
    required bool recall,
    required bool counted,
  }) {
    final subject = block.subjectKey;
    final info = context.info[subject];
    if (info == null) return;
    if (counted) {
      _minutes.update(
        subject,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
    }
    final limit = context.idleLimit;
    final seenAt = _contact[subject];
    if (context.idles(subject) &&
        limit != null &&
        context.profile.strategy.schedule == ScheduleMode.cycle) {
      final gap = day - (seenAt ?? context.firstNumber - 1);
      if (gap > limit) {
        _break(AuditRule.idleEliminatory, date, '$subject $gap dias');
      }
    }
    _contact[subject] = day;

    final name = context._fold(block.topic);
    final key = (subject, name);
    final topic = _topics[key];
    if (recall &&
        block.state == CalendarBlockState.planned &&
        (topic == null || topic.first != null && topic.first! >= day) &&
        !context.manual[subject]!.contains(name)) {
      _break(AuditRule.reviewBeforeStudy, date, '$subject $name');
    }
    final study = !recall && block.activity != StudyActivity.freeStudy;
    if (counted && study) _studies++;
    if (topic == null) {
      if (!study) return;
      _topics[key] = (first: day, soon: false, later: false);
      if (context.topics[subject]!.contains(name)) {
        _seen.update(subject, (n) => n + 1, ifAbsent: () => 1);
        final cutoff = context.coverageCutoff;
        if (cutoff == null || date.isBefore(cutoff)) {
          _covered.update(subject, (n) => n + 1, ifAbsent: () => 1);
        }
      }
      return;
    }
    final age = topic.first == null ? 0 : day - topic.first!;
    // Revisar de novo um tópico de matéria leve também é repetir.
    final again =
        study && (age > 0 || topic.first == null) ||
        recall && !info.core && age > 0;
    if (again && name.isNotEmpty && counted) {
      final unseen = (_seen[subject] ?? 0) < context.topics[subject]!.length;
      final programmed =
          topic.first != null &&
          (age <= 4 && !topic.soon ||
              (info.core || recall) && age >= 5 && age <= 10 && !topic.later);
      // Nos dois últimos dias não se abre tópico: repetir é o certo.
      if (unseen && !programmed && (left == null || left > 2)) _repeats++;
    }
    if (age > 0 && block.activity != StudyActivity.theory) {
      _topics[key] = (
        first: topic.first,
        soon: topic.soon || age <= 3,
        later: topic.later || age >= 5 && age <= 10,
      );
    }
  }

  PlanAudit finish() {
    final found = [...violations];
    final limit = context.idleLimit;
    final exam = context.examNumber;
    if (limit != null &&
        context.profile.strategy.schedule == ScheduleMode.cycle) {
      final end = exam == null
          ? context.lastNumber
          : min(context.lastNumber, exam - 3);
      for (final key in context.info.keys) {
        if (!context.idles(key)) continue;
        final gap = end - (_contact[key] ?? context.firstNumber - 1);
        if (gap > limit) {
          found.add((
            rule: AuditRule.idleEliminatory,
            date: context.firstDay.add(
              Duration(days: end - context.firstNumber),
            ),
            detail: '$key $gap dias',
          ));
        }
      }
    }
    var missing = 0, coreSeen = 0;
    final soon = <String, (int, int)>{}, later = <String, (int, int)>{};
    for (final MapEntry(key: (subject, name), value: topic)
        in _topics.entries) {
      final info = context.info[subject];
      if (info == null || name.isEmpty) continue;
      if (info.core) coreSeen++;
      final first = topic.first;
      if (first == null) continue;
      if (context._studyBetween(first, 1, 3)) {
        final (done, all) = soon[subject] ?? (0, 0);
        soon[subject] = (done + (topic.soon ? 1 : 0), all + 1);
        if (!topic.soon) missing++;
      }
      if (info.core && context._studyBetween(first, 5, 8)) {
        final (done, all) = later[subject] ?? (0, 0);
        later[subject] = (done + (topic.later ? 1 : 0), all + 1);
      }
    }
    return PlanAudit._(
      found,
      _parts(soon, later),
      missingRetakes: missing,
      repeats: _repeats,
      coreSeen: coreSeen,
    );
  }

  Map<AuditPart, double> _parts(
    Map<String, (int, int)> soon,
    Map<String, (int, int)> later,
  ) {
    final info = context.info;
    final parts = <AuditPart, double>{};
    final studied = _minutes.values.fold(0, (a, b) => a + b);

    double deviation(double distance, double tolerance) =>
        100 * (1 - ((distance - tolerance) / _deviationRange).clamp(0.0, 1.0));

    if (info.isNotEmpty) {
      var distance = 0.0;
      for (final key in info.keys) {
        final actual = studied == 0 ? 0 : (_minutes[key] ?? 0) / studied;
        distance += (actual - context.targets[key]!).abs();
      }
      parts[AuditPart.shares] = studied == 0
          ? 0
          : deviation(distance / 2, _shareTolerance);
    }

    var covered = 0.0, weights = 0.0;
    for (final MapEntry(:key, value: subject) in info.entries) {
      final count = context.topics[key]!.length;
      final target = context.targets[key]!;
      if (count == 0 || target == 0) continue;
      final expected =
          (target * context.studyMinutesBeforeCutoff / minutesPerTopic)
              .ceil()
              .clamp(1, count);
      final done = context.coverageCutoff == null
          ? _seen[key] ?? 0
          : _covered[key] ?? 0;
      covered += subject.weight * min(1, done / expected);
      weights += subject.weight;
    }
    if (weights > 0) parts[AuditPart.coverage] = 100 * covered / weights;

    var spaced = 0.0;
    var spacedWeight = 0.0;
    for (final MapEntry(:key, value: (done, all)) in soon.entries) {
      var value = done / all;
      if (later[key] case (final late, final total)) {
        value = 0.6 * value + 0.4 * late / total;
      }
      spaced += info[key]!.weight * value;
      spacedWeight += info[key]!.weight;
    }
    parts[AuditPart.spacing] = spacedWeight == 0
        ? 100
        : 100 * spaced / spacedWeight;

    parts[AuditPart.variety] = _studies == 0
        ? 100
        : 100 * (1 - min(1.0, 3 * _repeats / _studies));

    final target = [...context.mixTarget];
    void unavailable(_Category category) {
      target[_Category.questions.index] += target[category.index];
      target[category.index] = 0;
    }

    final essays = context.themes > 0 && context.essayFits;
    final mocks = context.mockDuration != null;
    // Alvo que o horizonte não comporta vira questões.
    void reachable(_Category category, int minutes) {
      final limit = _used == 0 ? 0.0 : minutes / _used;
      if (target[category.index] <= limit) return;
      target[_Category.questions.index] += target[category.index] - limit;
      target[category.index] = limit;
    }

    if (essays) {
      reachable(_Category.essay, _expectedEssays() * _essayMinutes);
    } else {
      unavailable(_Category.essay);
    }
    if (mocks) {
      final full = _expectedMocks();
      reachable(
        _Category.timed,
        full * context.mockDuration! + maxDiagnosticBlock,
      );
      reachable(_Category.correction, (2 * full + 1) * maxCorrectionBlock);
    } else {
      unavailable(_Category.correction);
      unavailable(_Category.timed);
    }
    final all = _categories.fold(0, (a, b) => a + b);
    if (all > 0) {
      var distance = 0.0;
      for (var i = 0; i < target.length; i++) {
        distance += (_categories[i] / all - target[i]).abs();
      }
      parts[AuditPart.mix] = deviation(distance / 2, _mixTolerance);
    } else {
      parts[AuditPart.mix] = 0;
    }

    final use = _capacity == 0 ? _minUse : _used / _capacity;
    final waste = 200 * max(0.0, use - _maxUse);
    final filled = 100 * min(1.0, use / _minUse);
    parts[AuditPart.time] = (filled - waste).clamp(0.0, 100.0).toDouble();

    if (mocks) parts[AuditPart.mocks] = _mockScore();
    if (essays) parts[AuditPart.essays] = _essayScore();

    var risk = 0.0, threat = 0.0;
    for (final key in info.keys) {
      final deficit = context.deficit[key]!;
      final target = context.targets[key]!;
      if (deficit <= 0 || target <= 0) continue;
      final actual = studied == 0 ? 0 : (_minutes[key] ?? 0) / studied;
      risk += deficit * min(1, actual / target);
      threat += deficit;
    }
    parts[AuditPart.risk] = threat == 0 ? 100 : 100 * risk / threat;
    return parts;
  }

  /// Simulados completos que o horizonte pede.
  int _expectedMocks() {
    if (context.regime == StudyRegime.emergency || !context.mockFits) return 0;
    final rules = regimeRules[context.regime]!;
    final span = context.lastNumber - context.firstNumber + 1;
    return context.regime == StudyRegime.short
        ? (context.preparationDays! >= 18 ? 1 : 0)
        : max(0, (span - rules.mockFrom) ~/ rules.mockSpacing!);
  }

  double _mockScore() {
    final full = _mocks
        .where((m) => m.$2 != diagnosticTopic && m.$2 != miniMockTopic)
        .length;
    final int expected, done;
    if (context.regime == StudyRegime.emergency) {
      if (full > 0) return 0;
      expected =
          context.preparationDays! >= miniMockMinDays && context.miniMockFits
          ? 1
          : 0;
      done = _mocks.length;
    } else {
      expected = _expectedMocks();
      done = full;
    }
    final count = expected == 0 ? 1.0 : min(1.0, done / expected);
    var needed = 0, met = 0;
    for (final (day, topic) in _mocks) {
      bool within(int other, int from, int to) =>
          other - day >= from && other - day <= to;
      if (context._studyBetween(day, 1, 3)) {
        needed++;
        if (_corrections.any((c) => within(c, 1, 3))) met++;
      }
      if (topic != diagnosticTopic &&
          topic != miniMockTopic &&
          context._studyBetween(day, 2, 4)) {
        needed++;
        if (_retries.any((c) => within(c, 2, 4))) met++;
      }
    }
    return 50 * count + 50 * (needed == 0 ? 1 : met / needed);
  }

  int _expectedEssays() {
    if (context.regime == StudyRegime.emergency) {
      return context.preparationDays! >= emergencyEssayDays ? 1 : 0;
    }
    final span = context.lastDay.difference(context.firstDay).inDays + 1;
    final slow = min(span, slowEssayDays);
    final spacing = regimeRules[context.regime]!.essaySpacing;
    return max(1, slow ~/ spacing + (span - slow) ~/ 7);
  }

  double _essayScore() {
    final emergency = context.regime == StudyRegime.emergency;
    final expected = _expectedEssays();
    if (expected == 0) return 100;
    final full = [
      for (final essay in _essays)
        if (essay.$2 >= minDeepBlock) essay,
    ];
    final rewrites = _essays.length - full.length;
    final themes = {for (final essay in full) essay.$1}.length;
    final written = full.length;
    if (written == 0) return 0;
    return 50 * min(1, written / expected) +
        30 *
            (emergency || written == 1 ? 1 : min(1, rewrites / (written - 1))) +
        20 * min(1, themes / min(written, context.themes));
  }
}

int _dayOf(DateTime date) =>
    date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

DateTime _civil(DateTime date) => DateTime.utc(date.year, date.month, date.day);

/// Avalia um plano inteiro. [days] traz todos os dias do horizonte, inclusive
/// os livres. [inventoryAt] informa o inventário de cada semana quando o
/// desempenho do aluno muda ao longo do plano.
PlanAudit auditPlan({
  required List<AuditDay> days,
  required Goal goal,
  required Map<String, StudyInventory> inventory,
  required StudyProfile profile,
  Map<String, StudyInventory> Function(DateTime weekStart)? inventoryAt,
}) {
  final sorted = [
    for (final day in days)
      (date: _civil(day.date), available: day.available, blocks: day.blocks),
  ]..sort((a, b) => a.date.compareTo(b.date));
  if (sorted.isEmpty) {
    return PlanAudit._(
      const [],
      const {},
      missingRetakes: 0,
      repeats: 0,
      coreSeen: 0,
    );
  }
  final exam = goal.examDate == null ? null : _civil(goal.examDate!);
  // Depois da prova não há plano a julgar.
  final within = [
    for (final day in sorted)
      if (exam == null || day.date.isBefore(exam)) day,
  ];
  final horizon = within.isEmpty ? sorted : within;
  final available = {for (final day in horizon) day.date: day.available};
  final ledger = AuditLedger(
    AuditContext(
      goal: goal,
      profile: profile,
      inventory: inventory,
      inventoryAt: inventoryAt,
      firstDay: horizon.first.date,
      lastDay: horizon.last.date,
      availableOn: (date) => available[date] ?? 0,
    ),
  );
  for (final day in horizon) {
    ledger.add(day.date, day.available, day.blocks);
  }
  return ledger.finish();
}
