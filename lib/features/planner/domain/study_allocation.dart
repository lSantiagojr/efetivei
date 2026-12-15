/// Valor e prioridade de cada matéria e tópico, e a fatia do tempo que cada
/// uma deve receber. A prioridade de um tópico é
/// parte na nota × lacuna × facilidade de ganhar × incidência.
library;

import 'dart:math' show max, min;

import '../../catalog/domain/exam_catalog.dart' show fold;
import '../../goal/domain/goal.dart';
import 'study_activity.dart';
import 'study_calendar.dart' show ExamPart, StudyInventory;
import 'study_method.dart';
import 'subject_kind.dart';

typedef TopicInfo = ({
  String key,
  String name,
  int weight,

  /// Fração da matéria pela incidência; a soma dos tópicos dá 1.
  double incidence,

  /// Cai também em outra matéria.
  bool shared,
  double priority,
});

typedef SubjectInfo = ({
  /// Parte da matéria entre as objetivas (soma 1).
  double weight,

  /// Parte na nota quando o edital informa.
  double? examShare,
  bool estimated,
  double mastery,

  /// O quanto falta: pelo nível declarado e, depois, pelo medido.
  double gap,
  SubjectKind kind,
  double priority,

  /// Fatia do tempo de matéria.
  double target,

  /// Parte da prova com mínimo; nulo quando a matéria não elimina.
  String? part,
  ExamPart? examPart,
  bool core,

  /// Matéria que elimina sozinha.
  bool ownMinimum,
  bool strong,

  /// Parte projetada abaixo do mínimo com folga.
  bool underMinimum,

  /// Em ordem de prioridade.
  List<TopicInfo> topics,
});

/// Autores, leis e ideias que costumam aparecer em mais de uma matéria.
const _sharedWords = {
  'piaget',
  'vygotsky',
  'wallon',
  'freire',
  'ferreiro',
  'libaneo',
  'ldb',
  'eca',
  'bncc',
  'lbi',
  'inclusao',
  'inclusiva',
};

Set<String> _marks(String topic) => {
  for (final word in fold(topic).split(' '))
    if (_sharedWords.contains(word)) word == 'inclusiva' ? 'inclusao' : word,
};

/// Tópicos com nome de uma matéria, no banco e na leitura. Os que têm questões
/// vêm antes: ler sem ter o que praticar fica para depois.
List<(String, String)> topicNames(StudyInventory? source) {
  final found = <String, String>{};
  for (final activity in [StudyActivity.questions, StudyActivity.theory]) {
    for (final name in source?.topics[activity] ?? const <String?>[]) {
      if (name != null) found.putIfAbsent(fold(name), () => name);
    }
  }
  return [for (final entry in found.entries) (entry.key, entry.value)];
}

double _prior(SubjectLevel level) => switch (level) {
  SubjectLevel.never || SubjectLevel.hard => weakGap,
  SubjectLevel.medium => mediumGap,
  SubjectLevel.easy => strongGap,
};

double _ease(SubjectKind kind, double gap) => switch (kind) {
  SubjectKind.law => 1.0,
  SubjectKind.concept => 0.8,
  SubjectKind.procedure => gap >= weakThreshold ? 0.6 : 0.8,
  SubjectKind.news => 0.5,
  SubjectKind.skill => 0.7,
};

/// [boost] multiplica a prioridade de matérias, usado pela checagem final.
Map<String, SubjectInfo> subjectInfo(
  Goal goal,
  Map<String, StudyInventory> inventory, {
  Map<String, double> boost = const {},
}) {
  final keys = goal.levels.keys.toList();
  if (keys.isEmpty) return const {};
  final total = keys.fold(
    0.0,
    (sum, key) => sum + (inventory[key]?.weight ?? 1),
  );
  final weight = {
    for (final key in keys) key: (inventory[key]?.weight ?? 1) / total,
  };
  final gap = {
    for (final key in keys)
      key: () {
        final source = inventory[key];
        final tried = source?.attempted ?? 0;
        final missed = tried - (source?.correct ?? 0);
        return (gapPriorAnswers * _prior(goal.levels[key]!) + missed) /
            (gapPriorAnswers + tried);
      }(),
  };
  final kind = {
    for (final key in keys)
      key: inventory[key]?.kind ?? inferKind(inventory[key]?.name ?? key),
  };
  final names = {for (final key in keys) key: topicNames(inventory[key])};
  final marks = {
    for (final key in keys)
      key: {for (final (_, name) in names[key]!) ..._marks(name)},
  };

  // Parte da prova: o bloco do edital ou, sem ele, o mínimo da matéria.
  final partOf = <String, String>{};
  final ratio = <String, double>{};
  for (final key in keys) {
    final source = inventory[key];
    final part = source?.part;
    final minimum = part?.minimum ?? source?.minimumCorrect;
    if (minimum == null) continue;
    final name = part?.name ?? key;
    partOf[key] = name;
    ratio[name] = part?.ratio ?? source?.minimumRatio ?? defaultMinimumRatio;
  }
  final projected = <String, double>{};
  for (final name in ratio.keys) {
    final group = keys.where((key) => partOf[key] == name);
    final size = group.fold(0.0, (sum, key) => sum + weight[key]!);
    projected[name] =
        group.fold(0.0, (sum, key) => sum + weight[key]! * (1 - gap[key]!)) /
        size;
  }
  bool under(String key) {
    final name = partOf[key];
    return name != null && projected[name]! < ratio[name]! + minimumSlack;
  }

  final topics = <String, List<TopicInfo>>{};
  final priority = <String, double>{};
  for (final key in keys) {
    final source = inventory[key];
    final levels = {
      for (final MapEntry(key: name, value: level)
          in source?.incidence.entries ??
              const <MapEntry<String, TopicIncidence>>[])
        fold(name): level.weight,
    };
    final evidence = {
      for (final e
          in source?.assessment?.topics.entries ??
              const <MapEntry<String, (int, int)>>[])
        fold(e.key): e.value,
      for (final e
          in source?.topicResults.entries ??
              const <MapEntry<String, (int, int)>>[])
        fold(e.key): e.value,
    };
    double relativeGap(String topic) {
      final result = evidence[topic];
      if (result == null || result.$1 <= 0) return 1;
      final prior = gap[key]!;
      final errors = (result.$1 - result.$2).clamp(0, result.$1);
      final estimate =
          (gapPriorAnswers * prior + errors) / (gapPriorAnswers + result.$1);
      return (estimate / max(.01, prior)).clamp(.5, 2.0);
    }

    final sum = names[key]!.fold(
      0,
      (sum, topic) => sum + (levels[topic.$1] ?? TopicIncidence.medium.weight),
    );
    var value =
        weight[key]! *
        gap[key]! *
        _ease(kind[key]!, gap[key]!) *
        (boost[key] ?? 1);
    if (under(key)) {
      final name = partOf[key]!;
      final deficit = ratio[name]! - projected[name]!;
      value *= 1 + 2 * (deficit + minimumSlack) + 6 * max(0, deficit);
    }
    final others = {
      for (final other in keys)
        if (other != key) ...marks[other]!,
    };
    var extra = 0.0;
    final found = <(int, TopicInfo)>[];
    for (final (index, (topic, name)) in names[key]!.indexed) {
      final level = levels[topic] ?? TopicIncidence.medium.weight;
      final shared = _marks(name).any(others.contains);
      final part = level / sum;
      if (shared) extra += part * (sharedTopicBoost - 1);
      found.add((
        index,
        (
          key: topic,
          name: name,
          weight: level,
          incidence: part,
          shared: shared,
          priority:
              value *
              part *
              relativeGap(topic) *
              (shared ? sharedTopicBoost : 1),
        ),
      ));
    }
    found.sort((a, b) {
      final byLevel = b.$2.priority.compareTo(a.$2.priority);
      return byLevel == 0 ? a.$1.compareTo(b.$1) : byLevel;
    });
    topics[key] = [for (final entry in found) entry.$2];
    priority[key] = value * (1 + extra);
  }

  final shares = {for (final key in keys) key: inventory[key]?.examShare};
  final alone = {
    for (final key in keys)
      key:
          partOf[key] != null &&
          (inventory[key]?.part == null ||
              keys.where((other) => partOf[other] == partOf[key]).length == 1),
  };
  final strong = {for (final key in keys) key: gap[key]! <= strongThreshold};
  final bounds = {
    for (final key in keys)
      key: () {
        final share = shares[key] ?? weight[key]!;
        if (share >= dominantShare && keys.length > 1 && under(key)) {
          return (dominantFloor, .65);
        }
        if (share >= dominantShare && keys.length > 1 && !keys.any(under)) {
          return (dominantFloor, maxSubjectShare);
        }
        if (strong[key]! && !alone[key]!) {
          return (minSubjectShare, strongShare);
        }
        return (minSubjectShare, maxSubjectShare);
      }(),
  };
  final target = boundedShares(priority, bounds);
  return {
    for (final key in keys)
      key: (
        weight: weight[key]!,
        examShare: shares[key],
        estimated: inventory[key]?.shareEstimated ?? false,
        mastery: subjectMastery(
          goal.levels[key]!,
          inventory[key]?.attempted ?? 0,
          inventory[key]?.correct ?? 0,
        ),
        gap: gap[key]!,
        kind: kind[key]!,
        priority: priority[key]!,
        target: target[key]!,
        part: partOf[key],
        examPart: inventory[key]?.part,
        core:
            weight[key]! > 1 / keys.length + 1e-9 &&
            (shares[key] ?? weight[key]!) >= coreShare,
        ownMinimum: alone[key]!,
        strong: strong[key]!,
        underMinimum: under(key),
        topics: topics[key]!,
      ),
  };
}

/// Fatias proporcionais à prioridade dentro de (piso, teto) por matéria. Quando
/// os limites não fecham em 100% (poucas matérias), eles cedem.
Map<String, double> boundedShares(
  Map<String, double> priority,
  Map<String, (double, double)> bounds,
) {
  if (priority.isEmpty) return const {};
  var floors = {for (final key in priority.keys) key: bounds[key]!.$1};
  var caps = {for (final key in priority.keys) key: bounds[key]!.$2};
  double sum(Map<String, double> map) => map.values.fold(0.0, (a, b) => a + b);
  if (sum(caps) < 1) {
    caps = {for (final key in priority.keys) key: 1};
  }
  final low = sum(floors);
  if (low > 1) {
    floors = {for (final key in floors.keys) key: floors[key]! / low};
  }
  double share(String key, double factor) =>
      min(caps[key]!, max(floors[key]!, factor * max(priority[key]!, 1e-9)));
  var from = 0.0, to = 1e12;
  for (var i = 0; i < 200; i++) {
    final middle = (from + to) / 2;
    final total = priority.keys.fold(
      0.0,
      (sum, key) => sum + share(key, middle),
    );
    total > 1 ? to = middle : from = middle;
  }
  final result = {for (final key in priority.keys) key: share(key, from)};
  final total = sum(result);
  return {for (final key in result.keys) key: result[key]! / total};
}

/// Os tópicos de maior incidência que somam [paretoShare] da matéria.
List<TopicInfo> paretoTopics(SubjectInfo info) {
  if (info.topics.map((t) => t.weight).toSet().length < 2) return info.topics;
  var sum = 0.0;
  final found = <TopicInfo>[];
  final ordered = [...info.topics]
    ..sort((a, b) => b.weight.compareTo(a.weight));
  for (final topic in ordered) {
    if (sum >= paretoShare) break;
    found.add(topic);
    sum += topic.incidence;
  }
  return found;
}

/// O quarto dos tópicos de maior prioridade do objetivo.
Set<(String, String)> priorityTopics(Map<String, SubjectInfo> info) {
  final all = [
    for (final MapEntry(:key, :value) in info.entries)
      for (final topic in value.topics) ((key, topic.key), topic.priority),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  return {for (final entry in all.take((all.length + 3) ~/ 4)) entry.$1};
}
