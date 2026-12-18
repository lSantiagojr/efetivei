import 'package:uuid/uuid.dart';

import '../../mock/domain/mock_exam.dart';
import '../../questions/data/practice_store.dart';
import 'study_stats.dart';

/// O encerramento do simulado já grava a resposta no histórico. O ID
/// determinístico liga cada tentativa ao tempo daquela posição na prova.
Iterable<Answer> historyAnswers(
  PracticeSnapshot bank,
  Iterable<MockSession> exams,
) sync* {
  final timings = {
    for (final exam in exams)
      if (exam.finished)
        for (final e in exam.entries)
          if (!e.blank && !e.item.annulled && e.item.questionId != null)
            const Uuid().v5(exam.id, '${e.position}'): e,
  };
  for (final a in bank.attempts) {
    final entry = a.mode == 'mock' ? timings[a.id] : null;
    yield (
      subject: bank.byId[a.questionId]?.subjectKey ?? entry?.item.subjectKey,
      localDate: DateTime.fromMillisecondsSinceEpoch(a.answeredMillis),
      mode: a.mode,
      selected: a.selected,
      expected: a.expected,
      guessed: a.guessed,
      seconds: entry?.seconds,
    );
  }
}
