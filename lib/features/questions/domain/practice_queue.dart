import 'dart:convert';
import 'dart:math';

import '../../../core/db/database.dart';
import '../data/practice_store.dart';
import 'content_selection.dart';
import 'question_display.dart';

export '../../../core/db/database.dart' show PracticeQuestion;

ContentKey practiceContent(PracticeQuestion question) =>
    (subject: question.subjectKey, topic: question.topic);

enum PracticeFilter { all, authored, coordination, trueFalse, multiple }

/// Uma fila por visita. A ordem de repetição considera a última tentativa.
class PracticeQueue {
  /// Fila de um assunto do cronograma. Revisar sem erro pendente vira treino do
  /// assunto, para o bloco não abrir vazio.
  factory PracticeQueue.topic(
    PracticeSnapshot snapshot,
    String mode, {
    required String? subject,
    String? topic,
  }) {
    final queue = PracticeQueue(snapshot, mode, const []);
    queue.rows.removeWhere(
      (q) => q.subjectKey != subject || topic != null && q.topic != topic,
    );
    queue.subjects.removeWhere((id, _) => id != subject);
    return queue.rows.isEmpty && mode == 'errors'
        ? PracticeQueue.topic(
            snapshot,
            'practice',
            subject: subject,
            topic: topic,
          )
        : queue;
  }

  PracticeQueue(this.snapshot, this.mode, List<String> goals) {
    final ids = goals
        .map((id) => id.replaceFirst(RegExp('^catalog:'), ''))
        .toSet();
    for (final q in snapshot.questions) {
      if (mode == 'favorites' && !q.bookmarked ||
          mode == 'errors' && !snapshot.missed(q.id)) {
        continue;
      }
      rows.add(q);
      subjects[q.subjectKey] = q.subjectLabel;
    }
    final goalLabels = {
      for (final entry in subjects.entries)
        if (ids.contains(entry.key)) subjectDisplayKey(entry.value),
    };
    preferred = {
      for (final entry in subjects.entries)
        if (goalLabels.contains(subjectDisplayKey(entry.value))) entry.key,
    };
  }
  final PracticeSnapshot snapshot;
  final String mode;
  final rows = <PracticeQuestion>[];
  final subjects = <String, String>{};
  late final Set<String> preferred;
  final _details = <String, Map<String, dynamic>>{};
  Map<String, dynamic> details(PracticeQuestion q) => _details.putIfAbsent(
    q.id,
    () => jsonDecode(q.payload) as Map<String, dynamic>,
  );

  List<PracticeQuestion> match(
    PracticeFilter filter, {
    String? subject,
    String? topic,
  }) {
    return rows.where((q) {
      if (subject != null && q.subjectKey != subject ||
          topic != null && q.topic != topic) {
        return false;
      }
      return switch (filter) {
        PracticeFilter.all => true,
        PracticeFilter.authored => details(q)['source'] == 'Autoral',
        PracticeFilter.coordination =>
          (details(q)['profiles'] as Map?)?['boa-viagem-2026/79'] == 'P2',
        PracticeFilter.trueFalse => details(q)['options'].length == 2,
        PracticeFilter.multiple => details(q)['options'].length > 2,
      };
    }).toList();
  }

  List<PracticeQuestion> start(
    List<PracticeQuestion> pool,
    Random random, {
    int limit = 10,
  }) {
    final fresh = <PracticeQuestion>[],
        review = <PracticeQuestion>[],
        seen = <PracticeQuestion>[];
    for (final q in pool) {
      if (!snapshot.latest.containsKey(q.id)) {
        fresh.add(q);
      } else if (snapshot.missed(q.id)) {
        review.add(q);
      } else {
        seen.add(q);
      }
    }
    return [
      ...(fresh..shuffle(random)),
      ...(review..shuffle(random)),
      ...(seen..shuffle(random)),
    ].take(limit).toList();
  }
}
