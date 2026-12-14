/// Camada semanal: quantos minutos cada matéria recebe. Programação dinâmica em
/// passos de 5 min que maximiza Σ vₛ·(1 − e^(−xₛ/τₛ)), com
/// vₛ = pesoₛ·(0,85 − domínioₛ) + λ·déficit_eliminatórioₛ.
library;

import 'dart:math' show exp, max, min;
import 'dart:typed_data';

import '../../catalog/domain/exam_catalog.dart' show fold;
import '../../goal/domain/goal.dart';
import 'study_activity.dart';
import 'study_calendar.dart' show StudyInventory;
import 'study_method.dart';

/// Quanto o risco de eliminação pesa frente ao ganho de nota.
const riskWeight = 0.1;

/// Folga sobre o mínimo eliminatório antes de considerar a matéria segura.
const minimumSlack = 0.1;

/// Sem o número de questões do bloco, o mínimo vale metade delas.
const defaultMinimumRatio = 0.5;

typedef SubjectInfo = ({
  /// Parte da matéria entre as objetivas (soma 1).
  double weight,
  double mastery,

  /// Distância até o mínimo eliminatório com folga; zero quando não há ameaça.
  double deficit,

  /// Valor de estudar a matéria, usado na alocação.
  double value,
  int topics,

  /// Decide a nota: 30% ou mais e acima da média das demais.
  bool core,
  bool eliminatory,

  /// Teto da matéria na semana.
  double cap,
});

/// Tópicos com nome de uma matéria, na leitura e no banco.
Set<String> topicKeys(StudyInventory? source) => {
  for (final activity in [StudyActivity.theory, StudyActivity.questions])
    for (final name in source?.topics[activity] ?? const <String?>[])
      if (name != null) fold(name),
};

Map<String, SubjectInfo> subjectInfo(
  Goal goal,
  Map<String, StudyInventory> inventory,
) {
  final keys = goal.levels.keys.toList();
  if (keys.isEmpty) return const {};
  final total = keys.fold(
    0.0,
    (sum, key) => sum + (inventory[key]?.weight ?? 1),
  );
  final weight = {
    for (final key in keys) key: (inventory[key]?.weight ?? 1) / total,
  };
  final mastery = {
    for (final key in keys)
      key: subjectMastery(
        goal.levels[key]!,
        inventory[key]?.attempted ?? 0,
        inventory[key]?.correct ?? 0,
      ),
  };
  // Sem respostas, difícil com mínimo não fica atrás de quem nunca estudou.
  final judged = {
    for (final key in keys)
      key:
          goal.levels[key] == SubjectLevel.hard &&
              inventory[key]?.minimumCorrect != null &&
              (inventory[key]?.attempted ?? 0) == 0
          ? subjectMastery(SubjectLevel.never, 0, 0)
          : mastery[key]!,
  };
  // Matérias com o mesmo mínimo caem no mesmo bloco da prova.
  final groups = <(int, double), List<String>>{};
  for (final key in keys) {
    final source = inventory[key];
    if (source?.minimumCorrect case final minimum?) {
      (groups[(minimum, source!.minimumRatio ?? defaultMinimumRatio)] ??= [])
          .add(key);
    }
  }
  final deficit = <String, double>{};
  for (final MapEntry(key: (_, ratio), value: group) in groups.entries) {
    final threshold = ratio + minimumSlack;
    final size = group.fold(0.0, (sum, key) => sum + weight[key]!);
    final expected =
        group.fold(0.0, (sum, key) => sum + weight[key]! * judged[key]!) / size;
    if (expected >= threshold) continue;
    for (final key in group) {
      deficit[key] = max(0, threshold - judged[key]!);
    }
  }
  final objective = keys.fold(
    0.0,
    (sum, key) => sum + (inventory[key]?.examShare ?? 0),
  );
  final common = weeklyCap(keys.length);
  return {
    for (final key in keys)
      key: () {
        final share = inventory[key]?.examShare;
        final risk = deficit[key] ?? 0;
        final core =
            weight[key]! > 1 / keys.length + 1e-9 &&
            (share ?? weight[key]!) >= coreShare;
        // Quem decide a nota pode ocupar na semana a parte que vale na prova.
        var cap = core
            ? max(common, min(share ?? weight[key]!, heavyCap))
            : common;
        // O teto pela parte na prova afrouxa quando há risco de eliminação.
        if (share != null) {
          cap = min(cap, (maxShareMultiple + 5 * risk) * share / objective);
        }
        return (
          weight: weight[key]!,
          mastery: mastery[key]!,
          deficit: risk,
          value:
              weight[key]! * max(0.85 - judged[key]!, 0.05) + riskWeight * risk,
          topics: topicKeys(inventory[key]).length,
          core: core,
          eliminatory: inventory[key]?.minimumCorrect != null,
          cap: cap,
        );
      }(),
  };
}

/// Matérias que ficam de fora quando o tempo aperta: na emergência, as que
/// pesam menos que metade da média e não ameaçam eliminar; na reta final, as
/// fracas que pesam no máximo metade da média e não têm mínimo.
bool skipped(
  SubjectInfo info,
  int subjects, {
  required bool emergency,
  required bool closing,
}) {
  final half = 0.5 / subjects;
  if (emergency && info.weight < half - 1e-9 && info.deficit == 0) {
    return true;
  }
  return closing &&
      info.weight <= half + 1e-9 &&
      info.mastery < 0.4 &&
      !info.eliminatory;
}

/// Tempo de matéria numa semana: o orçamento sem a redação e a reescrita.
int subjectMinutes(int weekBudget, {required bool essay}) => max(
  minPracticeBlock,
  (weekBudget - (essay ? min(85, weekBudget ~/ 5) : 0)) ~/ 5 * 5,
);

/// Divide [minutes] entre as matérias. Cada uma recebe zero ou pelo menos um
/// bloco mínimo; zero só quando o tempo não dá para todas (ou na emergência).
Map<String, int> allocateMinutes(
  Map<String, SubjectInfo> info,
  int minutes, {
  bool emergency = false,
  bool closing = false,
}) {
  final keys = info.keys.toList();
  final total = minutes ~/ 5;
  const floor = minPracticeBlock ~/ 5;
  if (keys.isEmpty || total <= 0) return {for (final key in keys) key: 0};
  final out = {
    for (final key in keys)
      if (skipped(
        info[key]!,
        keys.length,
        emergency: emergency,
        closing: closing,
      ))
        key,
  };
  if (out.length == keys.length) out.clear();
  final active = keys.length - out.length;
  final optional = active * floor > total;
  // Tetos que deixariam tempo sem dono não valem.
  var cap = {
    for (final key in keys)
      if (!out.contains(key)) key: max(floor, (info[key]!.cap * total).floor()),
  };
  if (cap.values.fold(0, (a, b) => a + b) < total) {
    cap = {
      for (final key in cap.keys)
        key: max(
          floor,
          (max(info[key]!.cap, weeklyCap(active)) * total).ceil(),
        ),
    };
  }

  var best = Float64List(total + 1);
  final chosen = <List<int>>[];
  for (final key in keys) {
    final next = Float64List(total + 1);
    final choice = List.filled(total + 1, 0);
    final subject = info[key]!;
    final tau = max(3.0, total * subject.topics.clamp(3, 12) / 40);
    final limit = cap[key] ?? 0;
    final gain = [
      for (var x = 0; x <= limit; x++) subject.value * (1 - exp(-x / tau)),
    ];
    for (var left = 0; left <= total; left++) {
      // Sem bloco: só quando pode ficar de fora.
      var found = limit == 0 || optional ? best[left] : double.negativeInfinity;
      var taken = 0;
      for (var x = floor; x <= min(limit, left); x++) {
        final value = best[left - x] + gain[x];
        if (value > found + 1e-12) {
          found = value;
          taken = x;
        }
      }
      next[left] = found;
      choice[left] = taken;
    }
    best = next;
    chosen.add(choice);
  }
  var left = total;
  // Os ganhos só crescem, mas com pisos o melhor pode sobrar tempo.
  for (var x = total; x >= 0; x--) {
    if (best[x] > best[left] + 1e-12) left = x;
  }
  final result = <String, int>{};
  for (var i = keys.length - 1; i >= 0; i--) {
    final taken = chosen[i][left];
    result[keys[i]] = taken * 5;
    left -= taken;
  }
  return {for (final key in keys) key: result[key]!};
}

/// Fatias da semana, em fração do tempo de matéria.
Map<String, double> weeklyShares(
  Map<String, SubjectInfo> info,
  int minutes, {
  bool emergency = false,
  bool closing = false,
}) {
  final result = allocateMinutes(
    info,
    minutes,
    emergency: emergency,
    closing: closing,
  );
  final total = result.values.fold(0, (a, b) => a + b);
  return {
    for (final MapEntry(:key, :value) in result.entries)
      key: total == 0 ? 1 / result.length : value / total,
  };
}
