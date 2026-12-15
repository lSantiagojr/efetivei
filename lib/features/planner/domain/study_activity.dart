/// A ferramenta define o que pode ser medido. Tempo de leitura não é acerto.
enum StudyActivity {
  theory,
  questions,
  flashcards,
  review,
  mockExam,
  essay,
  freeStudy,

  /// Estudar a grade da banca e montar o esqueleto da redação.
  rubric,

  /// Corrigir a redação pela grade.
  grading,

  /// Reescrever o pior parágrafo da redação.
  rewrite,

  /// Estratégia de prova e logística.
  strategy,
}

/// Uma sessão concluída, com data e hora locais do momento de estudo.
/// Não inclui enunciados, redações, dados de conta nem conteúdo dos cartões.
final class StudySession {
  StudySession({
    required this.id,
    required this.activity,
    required this.startedAt,
    required this.subjectKey,
    this.topic,
    this.durationSeconds,
    this.attempted = 0,
    this.successful = 0,
  }) {
    if (id.trim().isEmpty ||
        subjectKey.trim().isEmpty ||
        topic != null && topic!.trim().isEmpty ||
        startedAt.isUtc ||
        (durationSeconds ?? 0) < 0 ||
        attempted < 0 ||
        successful < 0 ||
        successful > attempted ||
        attempted > 0 && !supportsScore ||
        attempted == 0 && (durationSeconds ?? 0) == 0) {
      throw ArgumentError('Sessão de estudo inválida.');
    }
  }

  final String id, subjectKey;
  final String? topic;
  final StudyActivity activity;
  final DateTime startedAt;
  final int? durationSeconds;
  final int attempted, successful;

  /// Em flashcards, sucesso significa lembrar segundo o próprio aluno.
  bool get supportsScore => switch (activity) {
    StudyActivity.questions ||
    StudyActivity.mockExam ||
    StudyActivity.flashcards => true,
    _ => false,
  };
}
