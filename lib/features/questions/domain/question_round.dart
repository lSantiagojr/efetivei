enum CorrectionMode { immediate, atEnd }

typedef RoundQuestion = ({
  String id,
  String subject,
  String subjectLabel,
  String topic,
  Map<String, Object?> details,
});

typedef RoundAnswer = ({String id, String questionId, String choice});
typedef SubjectScore = ({String label, int correct, int total});

class RoundEntry {
  RoundEntry(this.question, this.attemptId);

  final RoundQuestion question;
  final String attemptId;
  String? choice;
  bool? correct;
  bool skipped = false;
  bool marked = false;

  RoundAnswer? get answer => switch (choice) {
    final String choice => (
      id: attemptId,
      questionId: question.id,
      choice: choice,
    ),
    null => null,
  };
}

class QuestionRound {
  QuestionRound({
    required List<RoundQuestion> questions,
    required this.mode,
    required String Function() newAttemptId,
    this.deadline,
  }) : entries = List.unmodifiable(
         questions.map((question) => RoundEntry(question, newAttemptId())),
       );

  final List<RoundEntry> entries;
  final CorrectionMode mode;
  final DateTime? deadline;
  int index = 0;
  RoundEntry get current => entries[index];

  int? remainingSeconds(DateTime now) {
    final milliseconds = deadline?.difference(now).inMilliseconds;
    if (milliseconds == null) return null;
    return milliseconds <= 0 ? 0 : (milliseconds + 999) ~/ 1000;
  }

  List<int> get open => [
    for (final (i, entry) in entries.indexed)
      if (mode == CorrectionMode.immediate
          ? entry.correct == null
          : entry.answer == null)
        i,
  ];

  void visit(int destination) {
    if (destination != index && current.choice == null) current.skipped = true;
    index = destination;
  }

  List<RoundEntry> get drafts => entries
      .where((entry) => entry.answer != null && entry.correct == null)
      .toList();

  int get correct => entries.where((entry) => entry.correct == true).length;

  Set<String> get incorrectIds => {
    for (final entry in entries)
      if (entry.correct == false) entry.question.id,
  };

  List<SubjectScore> get subjectScores {
    final scores = <String, SubjectScore>{};
    for (final entry in entries) {
      final question = entry.question;
      final previous = scores[question.subject];
      scores[question.subject] = (
        label: question.subjectLabel,
        correct: (previous?.correct ?? 0) + (entry.correct == true ? 1 : 0),
        total: (previous?.total ?? 0) + 1,
      );
    }
    return scores.values.toList()..sort((a, b) {
      final byAccuracy = (b.correct * a.total).compareTo(a.correct * b.total);
      return byAccuracy == 0 ? a.label.compareTo(b.label) : byAccuracy;
    });
  }
}
