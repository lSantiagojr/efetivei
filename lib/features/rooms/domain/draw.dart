import 'dart:math';

import '../../questions/domain/content_selection.dart';

/// Alterna matérias e redistribui as vagas quando uma delas se esgota.
List<T> balancedDraw<T>(
  Iterable<T> pool,
  ContentSelection selection,
  ContentKey Function(T) key,
  Random random,
) {
  final bins = <String, List<T>>{};
  for (final item in pool) {
    final k = key(item);
    if (selection.includes(k)) (bins[k.subject] ??= []).add(item);
  }
  final groups = bins.values.toList()..shuffle(random);
  for (final group in groups) {
    group.shuffle(random);
  }
  final result = <T>[];
  while (groups.isNotEmpty) {
    for (final group in groups) {
      result.add(group.removeLast());
    }
    groups.removeWhere((g) => g.isEmpty);
  }
  return result;
}

String distribution(List<Map<String, dynamic>> batch) {
  final counts = <String, int>{};
  for (final q in batch) {
    counts.update(q['subject_name'], (n) => n + 1, ifAbsent: () => 1);
  }
  return counts.entries.map((e) => '${e.value} de ${e.key}').join(' · ');
}

Map<String, dynamic> roomSummary(
  List<Map<String, dynamic>> batch,
  int? minutes,
) {
  String label(String value) =>
      String.fromCharCodes(value.replaceAll('\u0000', '').trim().runes.take(80))
          .trim();
  final content = <(String, String)>{
    for (final q in batch)
      (
        switch (label(q['subject_name'])) {
          '' => 'Sem matéria',
          final name => name,
        },
        label(q['topic']),
      ),
  };
  return {
    'question_count': batch.length,
    'minutes': minutes,
    'seconds': null,
    'content': [
      for (final (subject, topic) in content) [subject, topic],
    ],
  };
}
