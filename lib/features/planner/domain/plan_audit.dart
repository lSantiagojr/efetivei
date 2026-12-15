/// Avaliador puro de um plano de várias semanas: regras duras, nota de 0 a 100
/// e a checagem final ([AuditGap]) que o gerador usa antes de entregar.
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

  /// Método que não combina com o tipo da matéria, ou motivo que contradiz a
  /// atividade.
  methodMismatch,
}

enum AuditPart {
  /// Fatia de cada matéria perto do alvo.
  shares,

  /// Tópicos de maior incidência vistos antes dos dias sem conteúdo novo.
  coverage,

  /// Retomada em 1–3 dias e prioritários na última semana.
  spacing,

  /// Não dar o terceiro contato com tópico importante ainda não visto.
  variety,

  /// Teoria sob controle e questões como maior parte.
  mix,

  /// Uso de pelo menos 90% do tempo.
  time,

  /// Simulados corrigidos.
  mocks,

  /// Redações corrigidas, com temas inéditos.
  essays,

  /// Partes com mínimo recebendo tempo e contatos.
  risk,
}

const auditWeights = <AuditPart, int>{
  AuditPart.shares: 20,
  AuditPart.coverage: 15,
  AuditPart.spacing: 15,
  AuditPart.variety: 10,
  AuditPart.mix: 10,
  AuditPart.time: 10,
  AuditPart.mocks: 8,
  AuditPart.essays: 7,
  AuditPart.risk: 5,
};

/// Desvio de fatia que ainda vale 100 e o que zera a nota.
const _shareTolerance = 0.08, _deviationRange = 0.30;

const _minUse = 0.90;
const _partTolerance = 0.10;

/// Dias de estudo seguidos sem contato tolerados numa parte eliminatória.
const _idleStudyDays = idlePartDays;

enum AuditCriterion {
  timeUse,
  partShares,
  partContacts,
  topTopics,
  priorityContacts,
  corrections,
  newContent,
  coherence,
}

/// Critério não cumprido, com texto legível. [subjects] recebem mais
/// prioridade quando o gerador tenta consertar.
typedef AuditGap = ({
  AuditCriterion criterion,
  String message,
  List<String> subjects,
});

typedef AuditDay = ({
  DateTime date,
  int available,
  List<StudyCalendarBlock> blocks,
});

typedef AuditViolation = ({AuditRule rule, DateTime date, String detail});

final class PlanAudit {
  PlanAudit._(this.violations, this.parts, this.gaps);

  final List<AuditViolation> violations;

  /// Só os componentes que se aplicam ao objetivo.
  final Map<AuditPart, double> parts;
  final List<AuditGap> gaps;

  double get score {
    var sum = 0.0, weight = 0;
    for (final MapEntry(:key, :value) in parts.entries) {
      sum += value * auditWeights[key]!;
      weight += auditWeights[key]!;
    }
    return weight == 0 ? 100 : sum / weight;
  }
}

/// Se o bloco usa um método que não serve para o tipo da matéria, ou se o
/// motivo descreve outra atividade.
String? methodProblem(
  StudyCalendarBlock block,
  SubjectKind kind, {
  required bool hasQuestions,
  bool manual = false,
}) {
  final reason = fold(block.reason ?? '');
  final activity = block.activity;
  final theory = activity == StudyActivity.theory;
  final recall =
      activity == StudyActivity.review || activity == StudyActivity.flashcards;
  if (kind == SubjectKind.skill && !manual) {
    if (recall) return 'habilidade não usa revisão nem cartões';
    if (theory && hasQuestions) return 'habilidade só com prática';
  }
  if (kind == SubjectKind.law && theory && block.minutes > maxLawTheoryBlock) {
    return 'leitura de lei longa demais';
  }
  if (kind == SubjectKind.procedure &&
      activity == StudyActivity.flashcards &&
      !reason.contains('formulas')) {
    return 'cartões de cálculo só para fórmulas';
  }
  if (reason.contains('exemplo resolvido') &&
      !(theory && kind == SubjectKind.procedure)) {
    return 'exemplo resolvido fora de teoria de cálculo';
  }
  if (reason.startsWith('cartoes') && activity != StudyActivity.flashcards) {
    return 'motivo fala de cartões';
  }
  if (reason.startsWith('lei seca') && !(theory && kind == SubjectKind.law)) {
    return 'motivo fala de lei seca';
  }
  if (reason.startsWith('retrospectiva') &&
      !(theory && kind == SubjectKind.news)) {
    return 'motivo fala de retrospectiva';
  }
  if (reason.contains('min de questoes') &&
      activity != StudyActivity.questions) {
    return 'motivo fala de questões';
  }
  return null;
}

bool _isWhole(StudyCalendarBlock block) =>
    block.subjectKey == wholeExamKey ||
    block.activity == StudyActivity.mockExam;

(int, int) _durationRange(StudyCalendarBlock block, SubjectKind? kind) {
  final topic = block.topic;
  final whole = block.subjectKey == wholeExamKey;
  return switch (block.activity) {
    StudyActivity.mockExam => (
      minDiagnosticBlock,
      topic == diagnosticTopic ? 120 : 1440,
    ),
    StudyActivity.essay => (smallEssayBlock, maxEssayBlock),
    StudyActivity.grading => (minGradingBlock, 30),
    StudyActivity.rewrite => (rewriteBlock, 30),
    StudyActivity.rubric => (20, maxRubricBlock),
    StudyActivity.strategy => (minStrategyBlock, strategyBlock),
    StudyActivity.review when whole => switch (topic) {
      notebookTopic => (minReviewBlock, maxNotebookBlock),
      mockRetryTopic => (retryBlock, maxRubricBlock),
      wildcardTopic => (wildcardBlock, maxRubricBlock),
      _ => (minCorrectionBlock, maxCorrectionBlock),
    },
    StudyActivity.review ||
    StudyActivity.flashcards => (minReviewBlock, maxReviewBlock),
    StudyActivity.questions => (shortPracticeBlock, maxDeepBlock),
    StudyActivity.theory => (
      minTheoryBlock,
      kind == SubjectKind.law ? maxLawTheoryBlock : maxTheoryBlock,
    ),
    StudyActivity.freeStudy => (1, 1440),
  };
}

typedef _Sitting = ({int day, String? topic, int minutes});

int _number(DateTime date) =>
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
  final exam = goal.examDate == null ? null : _civil(goal.examDate!);
  final sorted = [
    for (final day in days)
      (date: _civil(day.date), available: day.available, blocks: day.blocks),
  ]..sort((a, b) => a.date.compareTo(b.date));
  // Depois da prova não há plano a julgar.
  final within = [
    for (final day in sorted)
      if (exam == null || day.date.isBefore(exam)) day,
  ];
  if (within.isEmpty || goal.levels.isEmpty) {
    return PlanAudit._(const [], const {}, const []);
  }

  final firstDay = within.first.date, lastDay = within.last.date;
  final first = _number(firstDay);
  final preparation = exam?.difference(firstDay).inDays;
  final emergency = regimeFor(preparation) == StudyRegime.emergency;
  final noNew = preparation == null ? 0 : noNewDays(preparation);
  final reachesExam = exam != null && exam.difference(lastDay).inDays <= 2;
  int? left(DateTime date) => exam?.difference(date).inDays;
  int capacity(AuditDay day) =>
      dayCapacity(day.date, day.available, left(day.date));

  // Metas: média das semanas, pesada pelo tempo de cada uma.
  final info = subjectInfo(goal, inventory);
  final targets = <String, double>{};
  var weighted = 0;
  for (var i = 0; i < within.length; i += 7) {
    final week = within.skip(i).take(7);
    final minutes = week.fold(0, (sum, day) => sum + capacity(day));
    if (minutes == 0) continue;
    final current = inventoryAt == null
        ? info
        : subjectInfo(goal, inventoryAt(within[i].date));
    for (final MapEntry(:key, :value) in current.entries) {
      targets.update(
        key,
        (sum) => sum + value.target * minutes,
        ifAbsent: () => value.target * minutes,
      );
    }
    weighted += minutes;
  }
  for (final key in info.keys) {
    targets[key] = weighted == 0 ? info[key]!.target : targets[key]! / weighted;
  }

  final studied = {
    for (final key in info.keys)
      key: {
        for (final topic in inventory[key]?.studiedTopics ?? const <String>[])
          fold(topic),
      },
  };
  final manual = {
    for (final key in info.keys)
      key: {
        for (final topic
            in inventory[key]?.topics[StudyActivity.review] ??
                const <String?>[])
          fold(topic ?? ''),
      },
  };
  bool has(String key, StudyActivity activity) =>
      inventory[key]?.topics[activity]?.isNotEmpty ?? false;

  final violations = <AuditViolation>[];
  void broke(AuditRule rule, DateTime date, String detail) =>
      violations.add((rule: rule, date: date, detail: detail));

  final minutes = <String, int>{};
  final contacts = <(String, String), List<int>>{};
  final sittings = <_Sitting>[];
  final corrections = <int, int>{};
  final essays = <({int day, String? theme})>[];
  final gradings = <int>[];
  final partWeeks = <(String, int), int>{};
  final idle = <String, int>{};
  final studyDays = <int>[];
  var used = 0, available = 0, mandatory = 0;
  var theory = 0, questions = 0, subjectStudy = 0;
  var lateTheory = 0, lateAll = 0;
  var lateNew = 0, contactCount = 0, repeats = 0;

  for (final day in within) {
    final date = day.date;
    final number = _number(date);
    final until = left(date);
    final room = capacity(day);
    if (room > 0) studyDays.add(number);
    var planned = 0, others = 0, total = 0;
    final daily = <String, int>{};
    final touched = <String>{};
    for (final block in day.blocks) {
      if (block.reason?.startsWith(optionalPrefix) ?? false) continue;
      final subject = block.subjectKey;
      final source = info[subject];
      final whole = _isWhole(block);
      total += block.minutes;
      mandatory += block.minutes;
      final generated = block.state == CalendarBlockState.planned;
      final names = inventory[subject];
      final kind = source == null || block.topic == null
          ? source?.kind
          : names?.topicKinds[block.topic] ??
                topicKind(source.kind, block.topic!);
      if (generated) {
        planned++;
        final (low, high) = _durationRange(block, kind);
        if (block.minutes % 5 != 0 ||
            block.minutes < low ||
            block.minutes > high) {
          broke(
            AuditRule.badDuration,
            date,
            '$subject ${block.activity.name} ${block.minutes}',
          );
        }
        if (block.endMinute > day.available) {
          broke(AuditRule.overAvailable, date, 'fim em ${block.endMinute}');
        }
        if (block.reason?.trim().isEmpty ?? true) {
          broke(AuditRule.emptyReason, date, subject);
        }
        if (block.activity == StudyActivity.mockExam &&
            until != null &&
            until <= 2) {
          broke(AuditRule.mockTooLate, date, 'a $until dias da prova');
        }
        if (!whole && kind != null) {
          final problem = methodProblem(
            block,
            kind,
            hasQuestions: has(subject, StudyActivity.questions),
            manual: manual[subject]!.contains(fold(block.topic ?? '')),
          );
          if (problem != null) {
            broke(AuditRule.methodMismatch, date, '$subject $problem');
          }
        }
      } else {
        others++;
      }
      if (until != null && until <= lateTheoryDays) {
        lateAll += block.minutes;
        if (block.activity == StudyActivity.theory) lateTheory += block.minutes;
      }
      switch (block.activity) {
        case StudyActivity.mockExam:
          sittings.add((
            day: number,
            topic: block.topic,
            minutes: block.minutes,
          ));
          for (final key in info.keys) {
            if (info[key]!.part case final part?) idle[part] = 0;
          }
        case StudyActivity.essay:
          essays.add((day: number, theme: block.topic));
        case StudyActivity.grading:
          gradings.add(number);
        case StudyActivity.review when subject == wholeExamKey:
          if (block.topic == null) {
            corrections.update(
              number,
              (n) => n + block.minutes,
              ifAbsent: () => block.minutes,
            );
          }
        default:
      }
      if (whole || source == null) continue;
      daily.update(
        subject,
        (n) => n + block.minutes,
        ifAbsent: () => block.minutes,
      );
      minutes.update(
        subject,
        (n) => n + block.minutes,
        ifAbsent: () => block.minutes,
      );
      final name = fold(block.topic ?? '');
      final key = (subject, name);
      final recall =
          block.activity == StudyActivity.review ||
          block.activity == StudyActivity.flashcards;
      final seen = contacts[key];
      if (recall &&
          generated &&
          (seen == null || seen.first >= number) &&
          !studied[subject]!.contains(name) &&
          !manual[subject]!.contains(name)) {
        broke(AuditRule.reviewBeforeStudy, date, '$subject $name');
      }
      subjectStudy += block.minutes;
      if (block.activity == StudyActivity.theory) theory += block.minutes;
      if (block.activity == StudyActivity.questions) {
        questions += block.minutes;
        if (source.part case final part?) {
          if (touched.add(part)) {
            partWeeks.update(
              (part, (number - first) ~/ 7),
              (n) => n + 1,
              ifAbsent: () => 1,
            );
          }
        }
      }
      if (seen == null) {
        contacts[key] = [number];
        contactCount++;
        if (!recall &&
            !studied[subject]!.contains(name) &&
            until != null &&
            until <= noNew) {
          lateNew++;
        }
      } else if (seen.last != number) {
        contactCount++;
        if (seen.length >= 2 && until != null && until > 7) {
          final level = source.topics
              .where((t) => t.key == name)
              .firstOrNull
              ?.weight;
          if (level != null &&
              source.topics.any(
                (t) =>
                    t.weight > level && !contacts.containsKey((subject, t.key)),
              )) {
            repeats++;
          }
        }
        seen.add(number);
      }
    }
    if (planned > 0) {
      final rules = dayRules(day.available);
      if (planned + others > rules.activities) {
        broke(AuditRule.tooManyActivities, date, '$planned blocos');
      }
      for (final MapEntry(:key, :value) in daily.entries) {
        if (value > maxSubjectPerDay) {
          broke(AuditRule.subjectDailyCap, date, key);
        }
      }
      if (total > day.available && others == 0) {
        broke(AuditRule.overAvailable, date, '$total de ${day.available} min');
      }
    }
    // A véspera tem teto próprio.
    if (room > 0 && until != 1) {
      available += room;
      used += min(total, room);
    }
    // Um contato em dia reduzido também encerra a sequência sem questões.
    for (final part in touched) {
      idle[part] = 0;
    }
    // Parte eliminatória parada.
    if (profile.strategy.schedule == ScheduleMode.cycle &&
        room >= minEssayBlock) {
      for (final part in {
        for (final key in info.keys)
          if (has(key, StudyActivity.questions)) ?info[key]!.part,
      }) {
        idle[part] = touched.contains(part) ? 0 : (idle[part] ?? 0) + 1;
        if (idle[part] == _idleStudyDays + 1 && (until == null || until > 2)) {
          broke(AuditRule.idleEliminatory, date, part);
        }
      }
    }
  }

  // ------------------------------------------------------------------ notas

  double deviation(double distance) =>
      100 *
      (1 - ((distance - _shareTolerance) / _deviationRange).clamp(0.0, 1.0));

  final parts = <AuditPart, double>{};
  final gaps = <AuditGap>[];
  void gap(
    AuditCriterion criterion,
    String message, [
    List<String> subjects = const [],
  ]) => gaps.add((criterion: criterion, message: message, subjects: subjects));

  final totalMinutes = minutes.values.fold(0, (a, b) => a + b);
  double actual(String key) =>
      totalMinutes == 0 ? 0 : (minutes[key] ?? 0) / totalMinutes;
  // Só se cobra matéria que tem o que estudar.
  final studiable = [
    for (final key in info.keys)
      if (has(key, StudyActivity.questions) || has(key, StudyActivity.theory))
        key,
  ];
  if (studiable.isNotEmpty) {
    final distance = info.keys.fold(
      0.0,
      (sum, key) => sum + (actual(key) - targets[key]!).abs(),
    );
    var shortfall = 0.0;
    for (final key in studiable) {
      final data = info[key]!;
      final share = data.examShare ?? 0;
      if (!data.underMinimum || share < dominantShare || mandatory == 0) {
        continue;
      }
      final direct = (minutes[key] ?? 0) / mandatory;
      // O tempo de simulados sem composição conhecida permanece separado.
      final floor = min(share * .5, targets[key]!);
      shortfall += max(0.0, floor - direct);
      if (reachesExam && studyDays.length >= 5 && direct < floor) {
        gap(
          AuditCriterion.partShares,
          '$key em risco: ${(direct * 100).round()}% do tempo obrigatório direto, referência ${(floor * 100).round()}%.',
          [key],
        );
      }
    }
    parts[AuditPart.shares] = totalMinutes == 0
        ? 0
        : max(0.0, deviation(distance / 2) - 200 * shortfall);
  }

  // Cobertura do que mais cai antes dos dias sem conteúdo novo.
  final cutoff = exam == null ? null : _number(exam) - noNew;
  final budgetBefore = within
      .where((day) => cutoff == null || _number(day.date) < cutoff)
      .fold(0, (sum, day) => sum + capacity(day));
  var covered = 0.0, coverage = 0.0;
  for (final key in studiable) {
    final pareto = paretoTopics(info[key]!);
    if (pareto.isEmpty) continue;
    final expected = (targets[key]! * budgetBefore / minutesPerTopic)
        .floor()
        .clamp(1, pareto.length);
    final done = pareto.where((topic) {
      final days = contacts[(key, topic.key)];
      return studied[key]!.contains(topic.key) ||
          days != null && (cutoff == null || days.first < cutoff);
    }).length;
    covered += targets[key]! * min(1, done / expected);
    coverage += targets[key]!;
  }
  if (coverage > 0) parts[AuditPart.coverage] = 100 * covered / coverage;

  // Retomada curta e, perto da prova, os prioritários de volta.
  final examNumber = exam == null ? null : _number(exam);
  var retaken = 0, opened = 0;
  final openedSubjects = <String>{};
  for (final MapEntry(key: (subject, name), value: days) in contacts.entries) {
    if (name.isEmpty || studied[subject]!.contains(name)) continue;
    final day = days.first;
    // Precisa de um dia de estudo para a volta, antes da véspera.
    if (!studyDays.any(
      (d) =>
          d > day && d - day <= 3 && (examNumber == null || examNumber - d > 1),
    )) {
      continue;
    }
    opened++;
    openedSubjects.add(subject);
    if (days.any((d) => d > day && d - day <= 3)) retaken++;
  }
  final top = priorityTopics(info);
  var fresh = 0, wanted = 0;
  if (reachesExam && !emergency) {
    for (final key in top) {
      final days = contacts[key];
      if (days == null) continue;
      wanted++;
      if (examNumber! - days.last <= 7) fresh++;
    }
  }
  if (reachesExam && opened > 0 && retaken == 0) {
    gap(
      AuditCriterion.priorityContacts,
      'Nenhum tema com oportunidade de retorno foi retomado em até três dias.',
      openedSubjects.toList(),
    );
  }
  var longGaps = 0, intervals = 0;
  for (final key in top) {
    final dates = contacts[key] ?? const <int>[];
    for (var i = 1; i < dates.length; i++) {
      intervals++;
      if (examNumber != null &&
          examNumber - dates[i - 1] <= shortDays &&
          dates[i] - dates[i - 1] > 10 &&
          studyDays.any((d) => d > dates[i - 1] && d < dates[i])) {
        longGaps++;
      }
    }
  }
  final soon = opened == 0 ? 1.0 : retaken / opened;
  parts[AuditPart.spacing] =
      100 *
      (wanted == 0 ? soon : 0.7 * soon + 0.3 * fresh / wanted) *
      (intervals == 0 ? 1 : 1 - longGaps / intervals);

  parts[AuditPart.variety] = contactCount == 0
      ? 100
      : 100 * (1 - min(1.0, 3 * repeats / contactCount));

  if (subjectStudy > 0) {
    final excess =
        max(0.0, theory / subjectStudy - 0.35) +
        max(0.0, 0.5 - questions / subjectStudy) +
        (lateAll == 0 ? 0.0 : max(0.0, lateTheory / lateAll - 0.10));
    parts[AuditPart.mix] = (100 - 300 * excess).clamp(0.0, 100.0);
  } else {
    parts[AuditPart.mix] = 0;
  }

  final use = available == 0 ? 1.0 : used / available;
  parts[AuditPart.time] = 100 * min(1.0, use / _minUse);
  if (available > 0 && use < _minUse) {
    gap(
      AuditCriterion.timeUse,
      'Só ${(use * 100).round()}% do tempo livre foi usado; a meta é '
      '${(_minUse * 100).round()}%.',
    );
  }

  // Simulados: quantos o prazo pede e se cabem, e a correção de cada um.
  int? nextStudyDay(int day) => studyDays.where((d) => d > day).firstOrNull;
  var corrected = 0, correctable = 0;
  final pool = Map.of(corrections);
  for (final sitting in sittings) {
    final next = nextStudyDay(sitting.day);
    if (next == null) continue;
    correctable++;
    var need = (sitting.minutes * mockCorrectionShare / 5).ceil() * 5;
    for (final day in [sitting.day, next]) {
      final use = min(need, pool[day] ?? 0);
      if (use > 0) pool[day] = pool[day]! - use;
      need -= use;
    }
    if (need <= 0) corrected++;
  }
  if (corrected < correctable) {
    gap(
      AuditCriterion.corrections,
      '${correctable - corrected} simulado(s) sem correção completa até o dia '
      'de estudo seguinte.',
    );
  }
  final durations = {
    for (final key in info.keys) ...?inventory[key]?.mockExams,
  };
  if (durations.isNotEmpty) {
    final full = durations.values.first ?? goal.durationMinutes ?? 0;
    final fits =
        full > 0 &&
        within.any((day) => capacity(day) >= min(full, objectiveMockMinutes));
    final span = within.length;
    final expected = emergency
        ? (preparation! >= 4 && reachesExam ? 1 : 0)
        : !fits
        ? 0
        : exam == null
        ? span ~/ longMockSpacing
        : preparation! < fullMockPreparation || !reachesExam
        ? 0
        : preparation < 28
        ? 1
        : max(1, (span - 7) ~/ mockSpacingMax);
    final done = sittings.where((s) {
      if (emergency) return s.topic == partialTopic;
      return s.topic != diagnosticTopic && s.topic != miniMockTopic;
    }).length;
    parts[AuditPart.mocks] =
        50 * (expected == 0 ? 1.0 : min(1.0, done / expected)) +
        50 * (correctable == 0 ? 1.0 : corrected / correctable);
  }

  // Redações.
  final themes = goal.essay == true
      ? {
          for (final key in info.keys)
            ...?inventory[key]?.topics[StudyActivity.essay],
        }.length
      : 0;
  if (themes > 0) {
    var graded = 0, gradable = 0;
    final free = [...gradings];
    for (final essay in essays) {
      final next = nextStudyDay(essay.day);
      if (next == null) continue;
      gradable++;
      final found = free.indexWhere((d) => d >= essay.day && d <= next);
      if (found >= 0) {
        free.removeAt(found);
        graded++;
      }
    }
    if (graded < gradable) {
      gap(
        AuditCriterion.corrections,
        '${gradable - graded} redação(ões) sem correção até o dia de estudo '
        'seguinte.',
      );
    }
    final share = info.keys
        .map((key) => inventory[key]?.essayShare)
        .nonNulls
        .firstOrNull;
    final spacing = share == null || share >= essayRelevantShare ? 1 : 2;
    final expected = emergency
        ? (preparation! <= 3 || weighted < twoEssayBudget ? 1 : shortEssayCount)
        : within.where((day) => capacity(day) >= smallEssayBlock).isEmpty
        ? 0
        : within.length ~/ (7 * spacing);
    final written = essays.length;
    final unique = {for (final essay in essays) essay.theme}.length;
    parts[AuditPart.essays] = expected == 0
        ? 100
        : written == 0
        ? 0
        : 50 * min(1.0, written / expected) +
              35 * (gradable == 0 ? 1.0 : graded / gradable) +
              15 * min(1.0, unique / min(written, themes));
  }

  // Partes com mínimo: tempo perto da meta e contatos toda semana.
  final partSubjects = <String, List<String>>{};
  for (final key in studiable) {
    (partSubjects[info[key]!.part ?? ''] ??= []).add(key);
  }
  final fullWeeks = [
    for (var i = 0; i + 7 <= within.length; i += 7)
      if (within.skip(i).take(7).where((d) => capacity(d) > 0).length >= 3 &&
          (exam == null || exam.difference(within[i].date).inDays > 7))
        i ~/ 7,
  ];
  var risk = 0.0, threats = 0.0;
  for (final MapEntry(key: part, value: group) in partSubjects.entries) {
    final target = group.fold(0.0, (sum, key) => sum + targets[key]!);
    final share = group.fold(0.0, (sum, key) => sum + actual(key));
    if (studyDays.length >= 5 && (share - target).abs() > _partTolerance) {
      final name = part.isEmpty ? 'Matérias sem mínimo' : part;
      gap(
        AuditCriterion.partShares,
        '$name ficou com ${(share * 100).round()}% do estudo; a meta é '
        '${(target * 100).round()}%.',
        share < target ? group : const [],
      );
    }
    if (part.isEmpty || !group.any((k) => has(k, StudyActivity.questions))) {
      continue;
    }
    final met = fullWeeks
        .where((w) => (partWeeks[(part, w)] ?? 0) >= partWeeklyContacts)
        .length;
    if (met < fullWeeks.length) {
      gap(
        AuditCriterion.partContacts,
        '$part ficou sem $partWeeklyContacts contatos com questões em alguma '
        'semana.',
        group,
      );
    }
    if (group.any((key) => info[key]!.underMinimum)) {
      final weeks = fullWeeks.isEmpty ? 1.0 : met / fullWeeks.length;
      risk += 0.5 * weeks + 0.5 * (target == 0 ? 1 : min(1.0, share / target));
      threats++;
    }
  }
  parts[AuditPart.risk] = threats == 0 ? 100 : 100 * risk / threats;

  if (reachesExam) {
    final missing = <String, List<String>>{};
    final once = <String, List<String>>{};
    for (final key in studiable) {
      for (final topic in info[key]!.topics) {
        if (studied[key]!.contains(topic.key)) continue;
        final days = contacts[(key, topic.key)];
        if (topic.weight == TopicIncidence.high.weight && days == null) {
          (missing[key] ??= []).add(topic.name);
        }
        if (!emergency &&
            top.contains((key, topic.key)) &&
            (days?.length ?? 0) < 2) {
          (once[key] ??= []).add(topic.name);
        }
      }
    }
    if (missing.isNotEmpty) {
      gap(
        AuditCriterion.topTopics,
        'Temas de maior incidência sem estudo: '
        '${missing.values.expand((v) => v).join(', ')}.',
        missing.keys.toList(),
      );
    }
    if (once.isNotEmpty) {
      gap(
        AuditCriterion.priorityContacts,
        'Temas prioritários com menos de 2 contatos: '
        '${once.values.expand((v) => v).join(', ')}.',
        once.keys.toList(),
      );
    }
  }
  if (lateNew > 0) {
    gap(
      AuditCriterion.newContent,
      '$lateNew tema(s) novo(s) nos últimos $noNew dia(s).',
    );
  }
  final mismatched = violations
      .where((v) => v.rule == AuditRule.methodMismatch)
      .length;
  if (mismatched > 0) {
    gap(
      AuditCriterion.coherence,
      '$mismatched bloco(s) com método incoerente.',
    );
  }
  return PlanAudit._(violations, parts, gaps);
}

/// A checagem final de uma janela nova, junto do que veio antes. O uso do
/// tempo vale só para os dias novos.
List<AuditGap> auditGaps({
  required Goal goal,
  required StudyProfile profile,
  required Map<String, StudyInventory> inventory,
  required List<StudyCalendarBlock> history,
  required List<AuditDay> days,
  void Function(int)? onViolations,
}) {
  if (days.isEmpty) return const [];
  final start = _civil(days.map((d) => d.date).reduce(_earliest));
  final past = <DateTime, List<StudyCalendarBlock>>{};
  for (final block in history) {
    (past[block.date] ??= []).add(block);
  }
  final all = [
    if (past.isNotEmpty)
      for (
        var date = past.keys.reduce(_earliest);
        date.isBefore(start);
        date = date.add(const Duration(days: 1))
      )
        (
          date: date,
          available: profile.availableOn(date, examDate: goal.examDate),
          blocks: past[date] ?? const <StudyCalendarBlock>[],
        ),
  ];
  PlanAudit audit(List<AuditDay> list) =>
      auditPlan(days: list, goal: goal, inventory: inventory, profile: profile);
  final combined = audit([...all, ...days]);
  onViolations?.call(combined.violations.length);
  return [
    ...combined.gaps.where((gap) => gap.criterion != AuditCriterion.timeUse),
    ...audit(days).gaps.where((gap) => gap.criterion == AuditCriterion.timeUse),
  ];
}

DateTime _earliest(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
