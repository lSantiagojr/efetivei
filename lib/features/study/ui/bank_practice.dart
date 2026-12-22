part of 'screens.dart';

class BankPracticeScreen extends StatefulWidget {
  const BankPracticeScreen({
    super.key,
    this.subjects = const [],
    this.mode = 'practice',
    this.historyOnly = false,
    this.quick = false,
    this.timed = false,
    this.pickFirst = false,
    this.crase = false,
    this.strictTopic = false,
    this.initialSubject,
    this.initialTopic,
  });

  final List<String> subjects;
  final String mode;
  final bool historyOnly, quick, timed, pickFirst, crase, strictTopic;
  final String? initialSubject, initialTopic;

  @override
  State<BankPracticeScreen> createState() => _BankPracticeState();
}

class _BankPracticeState extends State<BankPracticeScreen> {
  PracticeQueue? _queue;
  ContentSelection? _selection;
  bool _loading = false, _failed = false, _playing = false;
  PracticeFilter _filter = PracticeFilter.all;
  CorrectionMode _correction = CorrectionMode.immediate;
  int? _quantity = 10, _minutes;
  int _reviewLimit = 5;
  bool _customQuantity = false;
  String _quantityInput = '';
  final _filters = {
    PracticeFilter.all: 'Todas',
    PracticeFilter.coordination: 'Coordenador · Boa Viagem (P2)',
    PracticeFilter.authored: 'Autorais',
    PracticeFilter.multiple: 'Múltipla escolha',
    PracticeFilter.trueFalse: 'Certo ou errado',
  };

  @override
  void initState() {
    super.initState();
    if (widget.quick) _quantity = 5;
    if (widget.timed) {
      _correction = CorrectionMode.atEnd;
      _minutes = 10;
      _timeInput = '10';
    }
  }

  String? get _initialSubject => widget.crase ? 'pt' : widget.initialSubject;
  String? get _initialTopic => widget.crase ? 'Crase' : widget.initialTopic;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loading && _queue == null && !_failed) _load();
  }

  Future<void> _load() async {
    _loading = true;
    final result = await context.s.registry.run('practice.open', true);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = result is! ActionSuccess<PracticeSnapshot>;
      if (result case ActionSuccess(:final PracticeSnapshot value)) {
        final q = widget.strictTopic
            ? PracticeQueue.topic(
                value,
                widget.mode,
                subject: _initialSubject,
                topic: _initialTopic,
              )
            : PracticeQueue(value, widget.mode, widget.subjects);
        if (_queue == null && q.rows.isNotEmpty) {
          if (widget.pickFirst) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _pick(q, q.rows);
            });
          }
        }
        _queue = q;
        final subject = _initialSubject, topic = _initialTopic;
        _selection ??= subject == null
            ? ContentSelection.all(
                q.preferred.isNotEmpty
                    ? q.preferred
                    : widget.pickFirst
                    ? const <String>[]
                    : q.subjects.keys,
              )
            : ContentSelection({
                subject: topic == null ? null : {topic},
              });
      }
    });
  }

  Future<void> _pick(PracticeQueue q, List<PracticeQuestion> available) async {
    final items = [
      for (final row in q.rows)
        (subject: row.subjectKey, label: row.subjectLabel, topic: row.topic),
    ];
    final keys = available.map(practiceContent).toList();
    var choice = _selection!;
    final selected = await context.push<ContentSelection>(
      StatefulBuilder(
        builder: (context, update) => Scaffold(
          appBar: isDesktop(context)
              ? null
              : AppBar(title: const Text('Matérias e assuntos')),
          body: SafeArea(
            bottom: false,
            child: _pickerPage(
              context,
              ContentPicker(
                items: items,
                available: keys,
                selection: choice,
                goalSubjects: q.preferred,
                onChanged: (value) => update(() => choice = value),
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: RitmoTokens.pageInset,
              ),
              child: ActionButton(
                style: _touch,
                onPressed: () => Navigator.pop(context, choice),
                child: const Text('Usar seleção'),
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted && selected != null) setState(() => _selection = selected);
  }

  Future<void> _play(List<PracticeQuestion> pool, int quantity) async {
    if (_playing || pool.isEmpty) return;
    _playing = true;
    final q = _queue!;
    final session = context.s;
    final correction = _correction;
    final minutes = _minutes;
    final used = <String>{};
    final favorites = <String, bool>{};
    var items = q.start(pool, session.random, limit: quantity);
    while (mounted && items.isNotEmpty) {
      used.addAll(items.map((item) => item.id));
      final round = QuestionRound(
        questions: [
          for (final item in items)
            (
              id: item.id,
              subject: item.subjectKey,
              subjectLabel: item.subjectLabel,
              topic: item.topic,
              details: q.details(item),
            ),
        ],
        mode: correction,
        newAttemptId: const Uuid().v4,
        deadline: correction == CorrectionMode.atEnd && minutes != null
            ? session.now().add(Duration(minutes: minutes))
            : null,
      );
      PracticeSubmission submission(RoundAnswer answer) => (
        id: answer.id,
        questionId: answer.questionId,
        choice: answer.choice,
        mode: q.mode,
      );
      final next = await context.push<RoundNext>(
        QuestionPlayerScreen(
          round: round,
          clock: session.now,
          firstName: session.hasOwnName
              ? session.name.trim().split(RegExp(r'\s+')).first
              : null,
          avatar: switch (session.avatar) {
            final Uint8List photo => MemoryImage(photo),
            null => null,
          },
          isFavorite: (id) =>
              favorites[id] ?? q.snapshot.byId[id]?.bookmarked ?? false,
          setFavorite: (id, enabled) async {
            final result = await session.registry.run('practice.bookmark', (
              questionId: id,
              enabled: enabled,
            ));
            if (result is! ActionSuccess) return false;
            favorites[id] = enabled;
            return true;
          },
          saveAnswer: (answer) async {
            final result = await session.registry.run(
              'practice.answer',
              submission(answer),
            );
            return result is ActionSuccess<bool> ? result.value : null;
          },
          submitAnswers: (answers) async {
            final result = await session.registry.run(
              'practice.submit_round',
              answers.map(submission).toList(),
            );
            return result is ActionSuccess<List<bool>> ? result.value : null;
          },
        ),
      );
      if (!mounted) return;
      switch (next) {
        case RoundNext.retryIncorrect:
          items = items
              .where((item) => round.incorrectIds.contains(item.id))
              .toList();
        case RoundNext.more:
          final remaining = pool
              .where((item) => !used.contains(item.id))
              .toList();
          final repeated = pool
              .where((item) => used.contains(item.id))
              .toList();
          items = q.start(remaining, session.random, limit: quantity);
          items.addAll(
            q.start(repeated, session.random, limit: quantity - items.length),
          );
        case RoundNext.changeContent || null:
          items = [];
      }
    }
    if (!mounted) return;
    setState(() {
      _playing = false;
      _loading = true;
    });
    await _load();
  }

  Widget _pickerPage(BuildContext c, Widget picker) => isDesktop(c)
      ? DesktopPage(
          title: 'Matérias e assuntos',
          actions: _standaloneBack(c),
          body: picker,
        )
      : picker;

  void _history(PracticeQueue q) =>
      context.push(Builder(builder: (c) => _historyPage(c, q)));

  Widget _historyPage(BuildContext context, PracticeQueue q) {
    final bank = q.snapshot;
    String? historySubject;
    Widget historyList(String? subject) {
      final attempts = bank.attempts
          .where(
            (a) =>
                subject == null ||
                bank.byId[a.questionId]?.subjectKey == subject,
          )
          .toList();
      return ListView.builder(
        padding: const EdgeInsets.all(RitmoTokens.pageInset),
        itemCount: attempts.length,
        itemBuilder: (c, i) {
          final attempt = attempts[i];
          final question = bank.byId[attempt.questionId];
          final date = DateTime.fromMillisecondsSinceEpoch(
            attempt.answeredMillis,
          );
          final correct = attempt.expected == attempt.selected;
          return c.panel([
            c.hint(
              '${MaterialLocalizations.of(c).formatShortDate(date)} · ${TimeOfDay.fromDateTime(date).format(c)}',
            ),
            c.label(question?.topic ?? 'Questão arquivada'),
            if (question != null)
              Text(
                displayQuestionPrompt(q.details(question)['prompt']),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            gap,
            Text(
              '${correct ? 'Acerto' : 'Erro'} · sua resposta ${attempt.selected} · gabarito ${attempt.expected}',
            ),
          ]);
        },
      );
    }

    return Scaffold(
      appBar: isDesktop(context)
          ? null
          : AppBar(title: const Text('Histórico de respostas')),
      body: isDesktop(context)
          ? DesktopPage(
              title: 'Histórico de respostas',
              actions: _standaloneBack(context),
              body: StatefulBuilder(
                builder: (c, update) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: bank.attempts.isEmpty
                          ? c.panel([
                              c.label('Questões'),
                              const Text('Ainda não há respostas.'),
                              gap,
                              c.hint(
                                'Seu histórico será preenchido durante os treinos.',
                              ),
                            ])
                          : historyList(historySubject),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 4,
                      child: c.panel([
                        c.label('Banco de questões'),
                        if (bank.attempts.isNotEmpty)
                          DropdownButtonFormField<String>(
                            initialValue: historySubject,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Matéria',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: null,
                                child: Text('Todas'),
                              ),
                              for (final entry in q.subjects.entries.where(
                                (e) => bank.attempts.any(
                                  (a) =>
                                      bank.byId[a.questionId]?.subjectKey ==
                                      e.key,
                                ),
                              ))
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            onChanged: (value) =>
                                update(() => historySubject = value),
                          ),
                        Text('${bank.attempts.length} respostas registradas'),
                        if (bank.attempts.isNotEmpty)
                          c.hint(
                            '${bank.attempts.where((a) => a.selected == a.expected).length} acertos',
                          ),
                        gap,
                        c.action(
                          'Abrir banco de questões',
                          () =>
                              c.push(const BankPracticeScreen(pickFirst: true)),
                        ),
                        gap,
                        c.action(
                          'Caderno de erros',
                          () =>
                              c.push(const BankPracticeScreen(mode: 'errors')),
                          soft: true,
                        ),
                        c.action(
                          'Favoritas',
                          () => c.push(
                            const BankPracticeScreen(mode: 'favorites'),
                          ),
                          soft: true,
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
            )
          : SafeArea(child: historyList(null)),
    );
  }

  static const _touch = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(48, 48)),
    visualDensity: VisualDensity.standard,
  );

  @override
  Widget build(BuildContext c) {
    if (widget.historyOnly && _queue != null && !_loading && !_failed) {
      return _historyPage(c, _queue!);
    }
    final title = widget.historyOnly
        ? 'Histórico de respostas'
        : switch (widget.mode) {
            'errors' => 'Caderno de erros',
            'favorites' => 'Favoritas',
            _ => 'Treino',
          };
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _failed
        ? c.list([
            const Text('Não foi possível abrir as questões.'),
            gap,
            c.action('Tentar novamente', () {
              setState(() {
                _failed = false;
                _loading = true;
              });
              _load();
            }),
          ])
        : _setup(c, _queue!);
    return Scaffold(
      appBar: isDesktop(c) ? null : AppBar(title: Text(title)),
      body: SafeArea(
        child: isDesktop(c)
            ? DesktopPage(title: title, actions: _standaloneBack(c), body: body)
            : body,
      ),
    );
  }

  Widget _setup(BuildContext c, PracticeQueue q) {
    final available = q.match(_filter);
    final selection = _selection!;
    final pool = selection.filter(available, practiceContent);
    final count = min(pool.length, _quantity ?? 0);
    final attempts = q.snapshot.attempts;
    final subjects = selection.subjects;
    final goalOnly =
        q.preferred.isNotEmpty &&
        subjects.length == q.preferred.length &&
        q.preferred.every(
          (id) => subjects.containsKey(id) && subjects[id] == null,
        );
    final minutesValid =
        _correction == CorrectionMode.immediate ||
        _timeInput.isEmpty ||
        _minutes != null;
    final content = <Widget>[
      c.panel([
        Text(
          '${pool.length} ${pool.length == 1 ? 'questão disponível' : 'questões disponíveis'}',
          style: c.tt.headlineSmall,
        ),
        if (subjects.isNotEmpty)
          ExpansionTile(
            expansionAnimationStyle: MediaQuery.disableAnimationsOf(c)
                ? AnimationStyle.noAnimation
                : null,
            minTileHeight: 48,
            tilePadding: EdgeInsets.zero,
            title: Text(
              '${subjects.length} ${subjects.length == 1 ? 'matéria selecionada' : 'matérias selecionadas'}',
            ),
            children: [
              for (final entry in subjects.entries)
                ListTile(
                  title: Text(q.subjects[entry.key] ?? entry.key),
                  subtitle: Text(
                    entry.value?.join(', ') ?? 'Todos os assuntos',
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
            ],
          ),
        if (pool.isEmpty)
          c.panelHint(
            widget.strictTopic
                ? 'Ainda não há questões deste assunto. Escreva de memória o que lembra e confira no material.'
                : 'Sem questões nesta seleção. Altere o conteúdo ou os filtros.',
          ),
      ], color: c.colors.primaryContainer),
      if (pool.isEmpty && (widget.strictTopic || q.rows.isEmpty))
        c.action(
          widget.mode == 'practice' && !widget.strictTopic
              ? 'Voltar'
              : 'Abrir banco de questões',
          () {
            if (widget.mode == 'practice' && !widget.strictTopic) {
              Navigator.pop(c);
            } else {
              c.push(const BankPracticeScreen());
            }
          },
          soft: true,
        ),
      if (!widget.strictTopic && q.rows.isNotEmpty)
        OutlinedButton(
          style: _touch,
          onPressed: () => _pick(q, available),
          child: const Text('Escolher matérias e assuntos'),
        ),
      if (widget.strictTopic && _initialTopic != null) c.hint(_initialTopic!),
      if (pool.isNotEmpty) c.hint('Desafio da rodada · acertar todas'),
    ];
    final options = <Widget>[
      c.label('Quantidade'),
      Wrap(
        spacing: 8,
        children: [
          for (final size in [5, 10, 20, 30])
            _chip('$size', !_customQuantity && _quantity == size, () {
              _customQuantity = false;
              _quantity = size;
            }),
          _chip('Outra', _customQuantity, () {
            _customQuantity = true;
            _quantity = _positive(_quantityInput);
          }),
        ],
      ),
      if (_customQuantity)
        TextFormField(
          initialValue: _quantityInput,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Número de questões',
            errorText: _quantityInput.isNotEmpty && _quantity == null
                ? 'Digite um número maior que zero.'
                : null,
          ),
          onChanged: (value) => setState(() {
            _quantityInput = value;
            _quantity = _positive(value);
          }),
        ),
      c.label('Correção'),
      Wrap(
        spacing: 8,
        children: [
          _chip(
            'Corrigir na hora',
            _correction == CorrectionMode.immediate,
            () => _correction = CorrectionMode.immediate,
          ),
          _chip(
            'Corrigir no final',
            _correction == CorrectionMode.atEnd,
            () => _correction = CorrectionMode.atEnd,
          ),
        ],
      ),
      if (_correction == CorrectionMode.atEnd)
        TextFormField(
          initialValue: _timeInput,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Minutos',
            helperText: 'Tempo total opcional',
            errorText: minutesValid ? null : 'Digite de 1 a 525600 minutos.',
          ),
          onChanged: (value) => setState(() {
            _timeInput = value;
            final minutes = _positive(value);
            _minutes = minutes != null && minutes <= 525600 ? minutes : null;
          }),
        ),
      if (!widget.strictTopic)
        ExpansionTile(
          expansionAnimationStyle: MediaQuery.disableAnimationsOf(c)
              ? AnimationStyle.noAnimation
              : null,
          minTileHeight: 48,
          title: const Text('Filtros'),
          subtitle: _filter != PracticeFilter.all || goalOnly
              ? Text(
                  [
                    if (_filter != PracticeFilter.all) _filters[_filter]!,
                    if (goalOnly) 'Do meu objetivo',
                  ].join(' · '),
                )
              : null,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final entry in _filters.entries)
                  _chip(
                    entry.value,
                    _filter == entry.key,
                    () => _filter = entry.key,
                  ),
                if (q.preferred.isNotEmpty)
                  FilterChip(
                    visualDensity: VisualDensity.standard,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: const Text('Do meu objetivo'),
                    selected: goalOnly,
                    onSelected: (selected) => setState(
                      () => _selection = ContentSelection.all(
                        selected ? q.preferred : q.subjects.keys,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      if (q.rows.isEmpty && !widget.strictTopic)
        c.hint(
          q.mode == 'favorites'
              ? 'Favorite questões durante o treino para encontrá-las aqui.'
              : 'Faça uma rodada no banco para registrar suas respostas.',
        ),
      rule,
      c.line(
        Icons.history,
        'Histórico de respostas',
        '${attempts.length} respostas · ${attempts.where((a) => a.selected == a.expected).length} acertos',
        tap: attempts.isEmpty ? null : () => _history(q),
      ),
    ];
    final start = ActionButton(
      style: _touch,
      onPressed: count > 0 && minutesValid && !_playing
          ? () => _play(pool, count)
          : null,
      child: Text(count > 0 ? 'Começar · $count' : 'Começar'),
    );
    if (isDesktop(c)) {
      return ListView(
        children: [
          DesktopSplit(
            leading: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                c.panel(content),
                if (widget.mode != 'practice' && pool.isNotEmpty)
                  c.panel([
                    c.label('Questões da seleção'),
                    for (final question in pool.take(_reviewLimit)) ...[
                      c.line(
                        widget.mode == 'favorites'
                            ? Icons.bookmark_border
                            : Icons.replay,
                        displayQuestionPrompt(q.details(question)['prompt']),
                        '${question.subjectLabel} · ${question.topic}',
                        tap: _playing || !minutesValid
                            ? null
                            : () => _play([question], 1),
                      ),
                      rule,
                    ],
                    if (pool.length > _reviewLimit)
                      c.action(
                        'Ver mais questões',
                        () => setState(() => _reviewLimit += 5),
                        soft: true,
                      ),
                  ]),
              ],
            ),
            trailing: c.panel([
              ...options,
              gap,
              c.hint(
                '$count questões · ${_correction == CorrectionMode.atEnd && _minutes != null ? "$_minutes min" : "Sem limite de tempo"}',
              ),
              gap,
              start,
            ]),
          ),
        ],
      );
    }
    final setup = c.list([...content, ...options]);
    return Column(
      children: [
        Expanded(child: setup),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: RitmoTokens.pageInset,
          ),
          child: SizedBox(width: double.infinity, child: start),
        ),
      ],
    );
  }

  String _timeInput = '';

  int? _positive(String value) {
    final n = int.tryParse(value);
    return n != null && n > 0 ? n : null;
  }

  Widget _chip(String label, bool selected, VoidCallback onSelected) =>
      ChoiceChip(
        label: Text(label),
        selected: selected,
        visualDensity: VisualDensity.standard,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onSelected: (_) => setState(onSelected),
      );
}
