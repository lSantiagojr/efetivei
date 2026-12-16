part of 'screens.dart';

class BankPracticeScreen extends StatefulWidget {
  const BankPracticeScreen({
    super.key,
    this.subjects = const [],
    this.mode = 'practice',
    this.crase = false,
    this.strictTopic = false,
    this.initialSubject,
    this.initialTopic,
  });
  final List<String> subjects;
  final String mode;
  final bool crase, strictTopic;
  final String? initialSubject, initialTopic;
  @override
  State<BankPracticeScreen> createState() => _BankPracticeState();
}

class _BankPracticeState extends State<BankPracticeScreen> {
  PracticeQueue? queue;
  bool loading = false, failed = false;
  String? subject, topic;
  PracticeFilter filter = PracticeFilter.all;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loading && queue == null && !failed) _load();
  }

  Future<void> _load() async {
    loading = true;
    final result = await context.s.registry.run('practice.open', true);
    if (!mounted) return;
    setState(() {
      loading = false;
      failed = result is! ActionSuccess;
      if (result case ActionSuccess(:final value)) {
        final bank = value as PracticeSnapshot;
        final q = widget.strictTopic
            ? PracticeQueue.topic(
                bank,
                widget.mode,
                subject: widget.initialSubject,
                topic: widget.initialTopic,
              )
            : PracticeQueue(bank, widget.mode, widget.subjects);
        if (queue == null) {
          subject = widget.crase ? 'pt' : widget.initialSubject;
          topic = widget.crase ? 'Crase' : widget.initialTopic;
        }
        queue = q;
        if (!q.subjects.containsKey(subject)) {
          subject = null;
          topic = null;
        }
        if (topic != null &&
            !q.rows.any((r) => r.subjectKey == subject && r.topic == topic)) {
          topic = null;
        }
      }
    });
  }

  Future<void> _play(List<PracticeQuestion> rows) async {
    final q = queue!;
    final items = q.start(rows, context.s.random);
    if (items.isEmpty) return;
    await context.push(_BankRound(queue: q, items: items));
    if (!mounted) return;
    setState(() {
      loading = true;
    });
    await _load();
  }

  void _history(PracticeSnapshot bank) {
    final attempts = bank.attempts;
    context.push(
      Scaffold(
        appBar: AppBar(title: const Text('Histórico de respostas')),
        body: SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.all(RitmoTokens.pageInset),
            itemCount: attempts.length,
            itemBuilder: (c, i) {
              final a = attempts[i], q = bank.byId[a.questionId];
              final date = DateTime.fromMillisecondsSinceEpoch(
                a.answeredMillis,
              );
              final correct = a.expected == a.selected;
              return c.panel([
                c.hint(
                  '${MaterialLocalizations.of(c).formatShortDate(date)} · ${TimeOfDay.fromDateTime(date).format(c)}',
                ),
                c.label(q?.topic ?? 'Questão arquivada'),
                if (q != null)
                  Text(
                    queue!.details(q)['prompt'],
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                gap,
                Text(
                  '${correct ? 'Acerto' : 'Erro'} · sua resposta ${a.selected} · gabarito ${a.expected}',
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final title = switch (widget.mode) {
      'errors' => 'Caderno de erros',
      'favorites' => 'Favoritas',
      _ => 'Treino',
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : failed
            ? c.list([
                const Text('Não foi possível abrir as questões.'),
                gap,
                c.action('Tentar novamente', () {
                  setState(() {
                    failed = false;
                  });
                  _load();
                }),
              ])
            : _picker(c, queue!),
      ),
    );
  }

  Widget _picker(BuildContext c, PracticeQueue q) {
    final list = q.match(filter, subject: subject, topic: topic);
    final topics =
        q.rows
            .where((x) => x.subjectKey == subject)
            .map((x) => x.topic)
            .toSet()
            .toList()
          ..sort();
    final keys = q.subjects.keys.toList()
      ..sort((a, b) => q.subjects[a]!.compareTo(q.subjects[b]!));
    final attempts = q.snapshot.attempts;
    final labels = {
      PracticeFilter.all: 'Todas',
      PracticeFilter.coordination: 'Coordenador · Boa Viagem (P2)',
      PracticeFilter.authored: 'Autorais',
      PracticeFilter.multiple: '5 alternativas',
      PracticeFilter.trueFalse: 'Certo ou errado',
    };
    return c.list([
      c.panel([
        Text(
          '${list.length} ${list.length == 1 ? 'questão' : 'questões'}',
          style: c.tt.headlineSmall,
        ),
        c.panelHint(switch (q.mode) {
          'errors' =>
            'Ao acertar uma questão, ela sai da lista. O histórico permanece.',
          'favorites' => 'Use a estrela durante o treino para salvar questões.',
          _ =>
            'Até 10 por rodada. As questões inéditas para você vêm primeiro.',
        }),
        if (list.isNotEmpty) ...[
          gap,
          c.action(
            'Começar · ${min(list.length, 10)}',
            () => _play(list),
            icon: Icons.play_arrow,
          ),
        ],
      ], color: c.colors.primaryContainer),
      if (widget.strictTopic)
        c.hint(
          q.rows.isEmpty
              ? 'Ainda não há questões deste assunto. Escreva de memória o que lembra e confira no material.'
              : widget.initialTopic ?? 'Treino do plano',
        ),
      if (q.rows.isNotEmpty && !widget.strictTopic) ...[
        c.label('Seleção'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final f in labels.keys)
              ChoiceChip(
                label: Text(
                  labels[f]!,
                  maxLines: f == PracticeFilter.coordination ? 3 : null,
                  softWrap: f == PracticeFilter.coordination ? true : null,
                ),
                selected: filter == f,
                onSelected: (_) => setState(() {
                  filter = f;
                  if (f == PracticeFilter.coordination) {
                    subject = null;
                    topic = null;
                  }
                }),
              ),
          ],
        ),
        if (q.preferred.isNotEmpty) ...[
          c.label('Do seu objetivo'),
          Wrap(
            spacing: 8,
            children: [
              for (final k in q.preferred)
                ActionChip(
                  label: Text(q.subjects[k]!),
                  onPressed: () => setState(() {
                    subject = k;
                    topic = null;
                    filter = PracticeFilter.all;
                  }),
                ),
            ],
          ),
        ],
        gap,
        DropdownButtonFormField<String>(
          key: ValueKey('mat-$subject'),
          initialValue: subject ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Matéria'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Todas as matérias')),
            for (final k in keys)
              DropdownMenuItem(
                value: k,
                child: Text(q.subjects[k]!, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (key) => setState(() {
            subject = key == '' ? null : key;
            topic = null;
          }),
        ),
        if (subject != null) ...[
          gap,
          DropdownButtonFormField<String>(
            key: ValueKey('top-$subject-$topic'),
            initialValue: topic ?? '',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Assunto'),
            items: [
              const DropdownMenuItem(
                value: '',
                child: Text('Todos os assuntos'),
              ),
              for (final t in topics)
                DropdownMenuItem(
                  value: t,
                  child: Text(t, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (key) => setState(() {
              topic = key == '' ? null : key;
            }),
          ),
        ],
        if (list.isEmpty)
          c.hint('Sem itens para essa combinação. Altere a seleção.'),
        gap,
        c.hint(
          'Acervo piloto · classificação automática. Confira a vigência das normas.',
        ),
      ],
      rule,
      c.line(
        Icons.history,
        'Histórico de respostas',
        '${attempts.length} respostas · ${attempts.where((a) => a.selected == a.expected).length} acertos',
        tap: attempts.isEmpty ? null : () => _history(q.snapshot),
      ),
    ]);
  }
}

class _BankRound extends StatefulWidget {
  const _BankRound({required this.queue, required this.items});
  final PracticeQueue queue;
  final List<PracticeQuestion> items;
  @override
  State<_BankRound> createState() => _BankRoundState();
}

class _BankRoundState extends State<_BankRound> {
  int step = 0, score = 0;
  String? choice;
  bool saving = false, answered = false, marking = false;
  final bookmarks = <String, bool>{};
  String token = const Uuid().v4();
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _bookmark(PracticeQuestion q, bool enabled) async {
    if (marking) return;
    setState(() => marking = true);
    final result = await context.s.registry.run('practice.bookmark', (
      questionId: q.id,
      enabled: enabled,
    ));
    if (!mounted) return;
    if (result is ActionSuccess) {
      bookmarks[q.id] = enabled;
    } else {
      context.message('Não foi possível salvar a favorita.');
    }
    setState(() => marking = false);
  }

  Future<void> _confirm(PracticeQuestion q) async {
    if (saving || answered || choice == null) return;
    final s = context.s;
    setState(() => saving = true);
    final result = await s.registry.run('practice.answer', (
      id: token,
      questionId: q.id,
      choice: choice!,
      mode: widget.queue.mode,
    ));
    if (!mounted) return;
    if (result is! ActionSuccess) {
      setState(() => saving = false);
      context.message('A resposta não foi salva. Tente novamente.');
      return;
    }
    final right = result.value == true;
    setState(() {
      saving = false;
      answered = true;
      if (right) score++;
    });
  }

  void _next() {
    if (!answered) return;
    setState(() {
      step++;
      answered = false;
      choice = null;
      token = const Uuid().v4();
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext c) {
    final n = widget.items.length;
    if (step >= n) {
      return Scaffold(
        appBar: AppBar(title: const Text('Resultado')),
        body: SafeArea(
          child: c.list([
            c.panel([
              Text('$score de $n acertos', style: c.tt.headlineSmall),
              gap,
              c.hint('Respostas salvas no histórico deste aparelho.'),
            ]),
            c.action('Voltar à seleção', () => Navigator.pop(c)),
          ]),
        ),
      );
    }
    final q = widget.items[step], d = widget.queue.details(q);
    final options = Map<String, String>.from(d['options']);
    final marked = bookmarks[q.id] ?? q.bookmarked;
    final style = d['style'] == null ? '' : ' · estilo ${d['style']}';
    return Scaffold(
      appBar: AppBar(
        title: questionTitle(step + 1, n),
        actions: [
          IconButton(
            tooltip: marked ? 'Remover favorita' : 'Favoritar questão',
            onPressed: marking ? null : () => _bookmark(q, !marked),
            icon: Icon(marked ? Icons.star : Icons.star_border),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.all(RitmoTokens.pageInset),
              children: [
                SmoothProgress((step + 1) / n),
                gap,
                AnimatedSwitcher(
                  duration: Motion.of(c, Motion.fast),
                  reverseDuration: Duration.zero,
                  child: Column(
                    key: ValueKey(step),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      c.hint('${q.subjectLabel} · ${q.topic}'),
                      c.hint('${d['source']}$style'),
                      if (d['notice'] != null) c.hint(d['notice']),
                      if (d['passage'] case final String text) ...[
                        gap,
                        c.panel([ExamText(text, style: c.tt.bodyMedium)]),
                      ],
                      gap,
                      ExamText(
                        d['prompt'],
                        style: c.tt.bodyLarge,
                        figure: d['figure'],
                      ),
                      gap,

                      for (final item in options.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: OptionTile(
                            leading: Text(item.key),
                            state: switch ((
                              answered,
                              item.key == choice,
                              item.key == d['answer'],
                            )) {
                              (true, _, true) => OptionState.correct,
                              (true, true, false) => OptionState.incorrect,
                              (false, true, _) => OptionState.selected,
                              _ => OptionState.neutral,
                            },
                            onTap: answered || saving
                                ? null
                                : () => setState(() => choice = item.key),
                            child: Text(item.value),
                          ),
                        ),
                      AnimatedSize(
                        alignment: Alignment.topCenter,
                        duration: Motion.of(c),
                        curve: Motion.curve,
                        child: answered
                            ? c.panel([
                                Text(
                                  choice == d['answer']
                                      ? 'Resposta correta'
                                      : 'Resposta incorreta',
                                  style: c.tt.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Gabarito · ${d['answer']} — ${options[d['answer']]}',
                                ),
                                if (d['explanation']
                                    case final String explanation) ...[
                                  const SizedBox(height: 8),
                                  Text(explanation),
                                ],
                              ])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                c.action(
                  answered
                      ? (step + 1 == n ? 'Ver resultado' : 'Próxima questão')
                      : (saving ? 'Salvando…' : 'Confirmar resposta'),
                  answered
                      ? _next
                      : choice == null || saving
                      ? null
                      : () => _confirm(q),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
