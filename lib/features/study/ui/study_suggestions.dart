part of 'screens.dart';

class StudySuggestions extends StatefulWidget {
  const StudySuggestions({super.key});
  @override
  State<StudySuggestions> createState() => _StudySuggestionsState();
}

class _StudySuggestionsState extends State<StudySuggestions> {
  StudyInsights? report;
  Map<String, String> labels = {};
  bool loading = false, failed = false;
  int limit = 3;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loading && !failed && report == null) _load();
  }

  Future<void> _load() async {
    loading = true;
    final session = context.s;
    final result = await session.registry.run('practice.open', true);
    if (!mounted) return;
    final bank = result is ActionSuccess && result.value is PracticeSnapshot
        ? result.value as PracticeSnapshot
        : null;
    final data = bank ?? PracticeSnapshot([], []);
    final insights = localStudyInsights(
      bank: data,
      activities: session.recentActivity,
      referenceLocal: session.now().toLocal(),
    );
    setState(() {
      loading = false;
      failed = bank == null;
      labels = {for (final q in data.questions) q.subjectKey: q.subjectLabel};
      report = insights;
    });
  }

  Future<void> _practice(InsightScope scope) async {
    await context.push(
      scope.activity == StudyActivity.flashcards
          ? _Cards(scope: scope)
          : BankPracticeScreen(
              initialSubject: scope.subjectKey,
              initialTopic: scope.topic,
            ),
    );
    if (mounted) await _load();
  }

  String _when(StudyTimingGroup group) {
    if (group.weekday case final int weekday) {
      return const [
        'segunda',
        'terça',
        'quarta',
        'quinta',
        'sexta',
        'sábado',
        'domingo',
      ][weekday - 1];
    }
    return switch (group.shift!) {
      StudyShift.overnight => 'madrugada',
      StudyShift.morning => 'manhã',
      StudyShift.afternoon => 'tarde',
      StudyShift.evening => 'noite',
    };
  }

  Widget _suggestion(BuildContext c, StudySuggestion item) {
    final scope = item.evidence.scope, score = item.evidence.performance!;
    final cards = scope.activity == StudyActivity.flashcards;
    final label =
        labels[scope.subjectKey] ??
        catalog['SUBJ'][scope.subjectKey]?['n'] ??
        scope.subjectKey;
    final comparison = item.comparison;
    final text = switch (item.action) {
      StudySuggestionAction.practiceQuestions => 'Praticar o assunto',
      StudySuggestionAction.reviewMockExamErrors => 'Revisar erros do simulado',
      StudySuggestionAction.revisitForgottenCards => 'Revisar cartões',
      StudySuggestionAction.maintainPractice => 'Manter a prática',
      _ => 'Experimentar outro horário',
    };
    return c.panel([
      Text([label, ?scope.topic].join(' · '), style: c.tt.titleMedium),
      const SizedBox(height: 8),
      c.hint(
        '${cards ? "Cartões lembrados" : "Acertos"} · ${score.successful} de ${score.attempted} em ${score.activeDates} dias',
      ),
      gap,
      if (comparison != null) ...[
        Text(
          'Experimente estudar neste período — ${_when(comparison.suggested.group)}.',
        ),
        for (final sample in [comparison.suggested, comparison.observed])
          c.hint(
            '${_when(sample.group)} · ${sample.performance.successful} de ${sample.performance.attempted} em ${sample.performance.activeDates} dias',
          ),
      ] else if (scope.activity == StudyActivity.mockExam)
        Text(text)
      else
        c.action(text, () => _practice(scope), soft: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context,
        suggestions = report?.suggestions ?? const <StudySuggestion>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        c.label('Sugestões · últimos 28 dias'),
        if (failed) ...[
          c.hint('Não consegui abrir seu histórico de questões.'),
          c.action('Tentar de novo', () {
            setState(() => failed = false);
            _load();
          }, soft: true),
        ],
        if (loading)
          const LinearProgressIndicator()
        else if (!failed && suggestions.isEmpty && isDesktop(c))
          c.panel([
            c.label('Seu próximo treino'),
            c.hint(
              'As sugestões aparecem após pelo menos 15 tentativas em 3 dias no mesmo assunto e ferramenta.',
            ),
            gap,
            c.action(
              'Escolher um treino',
              () => _tool(c, 0, pick: true),
              soft: true,
            ),
          ])
        else if (!failed && suggestions.isEmpty) ...[
          c.hint(
            'Para sugerir um ajuste, buscamos pelo menos 15 tentativas em 3 dias no mesmo assunto e ferramenta.',
          ),
          c.action(
            'Escolher um treino',
            () => _tool(c, 0, pick: true),
            soft: true,
          ),
        ],
        if (isDesktop(c) && suggestions.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 3
                  : constraints.maxWidth >= 560
                  ? 2
                  : 1;
              final width =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(
                spacing: 12,
                children: [
                  for (final item in suggestions.take(limit))
                    SizedBox(width: width, child: _suggestion(c, item)),
                ],
              );
            },
          )
        else
          for (final item in suggestions.take(limit)) _suggestion(c, item),
        if (suggestions.length > limit)
          TextButton(
            onPressed: () => setState(() => limit += 3),
            child: const Text('Ver mais sugestões'),
          ),
      ],
    );
  }
}
