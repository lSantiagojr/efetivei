/// Contrato do simulado, comum à prova montada pelo app e à prova real.
library;

enum MockKind {
  diagnostic('Diagnóstico'),
  mini('Mini-simulado'),
  full('Simulado completo'),
  weak('Pontos fracos'),
  real('Prova real');

  const MockKind(this.label);
  final String label;
}

/// Parte da prova com nota própria. [minimum] é em acertos, já na proporção
/// das questões desta prova; nulo quando o edital não informa.
final class MockBlock {
  const MockBlock(this.name, {this.minimum, this.points = 1, this.weight = 1});
  final String name;
  final int? minimum;
  final num points, weight;

  Map<String, Object?> toJson() => {
    'name': name,
    'minimum': minimum,
    'points': points,
    'weight': weight,
  };
  factory MockBlock.fromJson(Map<String, Object?> json) => MockBlock(
    json['name']! as String,
    minimum: json['minimum'] as int?,
    points: json['points']! as num,
    weight: json['weight']! as num,
  );
}

/// Questão na ordem da prova. A anulada não tem [questionId] nem [expected];
/// o texto dela vem em [content], no mesmo formato do banco.
final class MockItem {
  const MockItem({
    required this.subjectKey,
    required this.block,
    this.questionId,
    this.expected,
    this.content,
  });
  final String subjectKey;
  final int block;
  final String? questionId, expected;
  final Map<String, Object?>? content;
  bool get annulled => expected == null;
}

/// Prova pronta para começar. [notices] avisa o que é estimado ou o que
/// faltou; nunca se completa com matéria alheia.
final class MockDraft {
  const MockDraft({
    required this.kind,
    required this.title,
    required this.minutes,
    required this.blocks,
    required this.items,
    this.notices = const [],
    this.sourceId,
    this.goalId,
    this.planBlock,
  });
  final MockKind kind;
  final String title;
  final int minutes;
  final List<MockBlock> blocks;
  final List<MockItem> items;
  final List<String> notices;
  final String? sourceId, goalId, planBlock;

  MockDraft forPlan(String? block) => MockDraft(
    kind: kind,
    title: title,
    minutes: minutes,
    blocks: blocks,
    items: items,
    notices: notices,
    sourceId: sourceId,
    goalId: goalId,
    planBlock: block,
  );
}

/// Resposta atual de uma posição da prova.
final class MockEntry {
  const MockEntry({
    required this.position,
    required this.item,
    this.selected,
    this.guessed = false,
    this.seconds = 0,
  });
  final int position;
  final MockItem item;
  final String? selected;
  final bool guessed;
  final int seconds;
  bool get blank => selected == null;
  bool get correct => !item.annulled && selected == item.expected;
}

/// Prova gravada no aparelho.
final class MockSession {
  const MockSession({
    required this.id,
    required this.kind,
    required this.title,
    required this.limitSeconds,
    required this.elapsedSeconds,
    required this.blocks,
    required this.entries,
    required this.startedAt,
    this.notices = const [],
    this.sourceId,
    this.goalId,
    this.planBlock,
    this.finishedAt,
  });
  final String id, title;
  final MockKind kind;
  final int limitSeconds, elapsedSeconds;
  final List<MockBlock> blocks;
  final List<MockEntry> entries;
  final List<String> notices;
  final String? sourceId, goalId, planBlock;
  final DateTime startedAt;
  final DateTime? finishedAt;
  bool get finished => finishedAt != null;

  /// O relógio só corre com a prova aberta.
  int get remainingSeconds => (limitSeconds - elapsedSeconds).clamp(0, 1 << 31);
}

typedef MockTally = ({
  int total,
  int correct,
  int wrong,
  int blank,
  int guessed,
  int guessedCorrect,
  int annulled,
  int seconds,
});

/// Resultado calculado das respostas gravadas. Anuladas saem da conta.
final class MockResult {
  MockResult(this.session);
  final MockSession session;

  MockTally get total => _tally(session.entries);
  List<(MockBlock, MockTally)> get blocks => [
    for (final (i, block) in session.blocks.indexed)
      (block, _tally(session.entries.where((e) => e.item.block == i))),
  ];
  Map<String, MockTally> get subjects {
    final groups = <String, List<MockEntry>>{};
    for (final e in session.entries) {
      (groups[e.item.subjectKey] ??= []).add(e);
    }
    return groups.map((key, value) => MapEntry(key, _tally(value)));
  }

  /// Nulo quando nenhum bloco tem mínimo conhecido.
  bool? get reachedMinimums {
    final known = blocks.where((b) => b.$1.minimum != null);
    if (known.isEmpty) return null;
    return known.every((b) => reached(b.$1, b.$2)!);
  }

  /// Mínimo do bloco, na proporção das questões válidas.
  static bool? reached(MockBlock block, MockTally tally) {
    final minimum = block.minimum;
    if (minimum == null) return null;
    final all = tally.total + tally.annulled;
    return tally.correct * all >= minimum * tally.total;
  }

  static MockTally _tally(Iterable<MockEntry> entries) {
    var correct = 0, wrong = 0, blank = 0, annulled = 0;
    var guessed = 0, lucky = 0, seconds = 0;
    for (final e in entries) {
      seconds += e.seconds;
      if (e.item.annulled) {
        annulled++;
        continue;
      }
      if (e.blank) {
        blank++;
        continue;
      }
      e.correct ? correct++ : wrong++;
      if (e.guessed) {
        guessed++;
        if (e.correct) lucky++;
      }
    }
    return (
      total: correct + wrong + blank,
      correct: correct,
      wrong: wrong,
      blank: blank,
      guessed: guessed,
      guessedCorrect: lucky,
      annulled: annulled,
      seconds: seconds,
    );
  }
}

/// Duração quando nem o objetivo nem o edital informam: três minutos por
/// questão e uma hora de redação, como nas provas municipais de 60 questões.
int estimatedMinutes(int questions, {bool essay = false}) =>
    questions * 3 + (essay ? 60 : 0);
