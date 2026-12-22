/// Dados da questão corrigida, preparados pelo jogador ou pela revisão.
class AssistantQuestion {
  const AssistantQuestion({
    this.passage,
    required this.prompt,
    required this.alternatives,
    required this.selectedAnswer,
    required this.correctAnswer,
  });

  final String? passage;
  final String prompt;
  final Map<String, String> alternatives;
  final String? selectedAnswer;
  final String? correctAnswer;

  String get request => [
    'Explique a questão e compare minha resposta com o gabarito.',
    if (passage case final String text when text.trim().isNotEmpty) text,
    prompt,
    for (final entry in alternatives.entries) '${entry.key}) ${entry.value}',
    'Minha resposta — ${selectedAnswer ?? 'em branco'}',
    'Gabarito — ${correctAnswer ?? 'indisponível'}',
  ].join('\n');
}
