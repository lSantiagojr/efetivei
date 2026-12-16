part of 'screens.dart';

const _icons = [
  Icons.bolt_outlined,
  Icons.schedule,
  Icons.copy_outlined,
  Icons.edit_outlined,
  Icons.description_outlined,
  Icons.replay,
  Icons.menu_book_outlined,
  Icons.bookmark_border,
];

class _Practice extends StatelessWidget {
  const _Practice();
  @override
  Widget build(BuildContext context) {
    final c = context, tools = entries('TOOLS');
    Widget tile(int i) => Material(
      color: c.colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.colors.outlineVariant),
      ),
      child: InkWell(
        onTap: () => _tool(c, i),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              c.iconBox(_icons[i], i),
              gap,
              Text(
                tools[i]['n'],
                style: c.tt.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              c.hint(tools[i]['d']),
            ],
          ),
        ),
      ),
    );
    return c.list([
      c.heading('Praticar'),
      InkWell(
        onTap: () => _tool(c, 0),
        child: c.panel([
          Row(
            children: [
              Icon(Icons.menu_book_outlined, color: c.colors.primary),
              gapX,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Banco de questões',
                      style: c.tt.titleSmall?.copyWith(color: c.colors.primary),
                    ),
                    c.hint('Treinar por matéria e consultar histórico'),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, color: c.colors.primary),
            ],
          ),
        ], color: c.colors.primaryContainer),
      ),
      for (int i = 0; i < 8; i += 2) ...[
        if (MediaQuery.textScalerOf(c).scale(14) > 22) ...[
          tile(i),
          gap,
          tile(i + 1),
        ] else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tile(i)),
                gapX,
                Expanded(child: tile(i + 1)),
              ],
            ),
          ),
        gap,
      ],
    ]);
  }
}

/// Matérias do banco que o objetivo cobre, inclusive as criadas pelo edital.
Future<List<String>> _bankSubjects(BuildContext c) async {
  final goals = GoalScope.of(c), goal = goals.goal;
  if (goal == null) return const [];
  final links = bankSubjects(
    goal,
    await loadExamCatalog(),
    customNames: {for (final id in goal.levels.keys) id: goals.subjectName(id)},
  );
  return {for (final ids in links.values) ...ids}.toList();
}

Future<void> _tool(BuildContext c, int i) async {
  // O simulado personalizado depende do objetivo; a prova real, não.
  if (i == 1 &&
      !await ensureGoal(c, const [
        GoalField.board,
        GoalField.subjects,
      ], 'o simulado')) {
    return;
  }
  if (!c.mounted) return;
  switch (i) {
    case 0:
      final ids = await _bankSubjects(c);
      if (c.mounted) c.push(BankPracticeScreen(subjects: ids));
    case 1:
      await _openMock(c);
    case 2:
      final ids = await _bankSubjects(c);
      if (c.mounted) c.push(_Cards(subjects: ids));
    case 3:
      _workshop(c);
    case 4:
      await _openMock(c, initial: MockKind.real);
    case 5:
    case 7:
      c.push(BankPracticeScreen(mode: i == 5 ? 'errors' : 'favorites'));
    case 6:
      c.push(const _Free());
  }
}

const _roundSize = 6;

class _RoomRound extends StatefulWidget {
  const _RoomRound(this.room);
  final Room room;
  @override
  State<_RoomRound> createState() => _RoomRoundState();
}

class _RoomRoundState extends State<_RoomRound> {
  bool initialized = false, failed = false;
  Timer? timer;
  Room get room => widget.room;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    _start();
  }

  /// Sorteia a rodada uma vez; ao voltar, continua a mesma.
  Future<void> _start() async {
    final s = context.s;
    if (room.questions.isEmpty) {
      final ids = await _bankSubjects(context);
      final result = await s.registry.run('practice.open', true);
      if (!mounted) return;
      if (result case ActionSuccess(:final PracticeSnapshot value)) {
        final queue = PracticeQueue(value, 'practice', ids);
        final own = queue.rows
            .where((q) => queue.preferred.contains(q.subjectKey))
            .toList();
        room.questions = [
          for (final q
              in queue
                  .start(own.isEmpty ? queue.rows : own, s.random)
                  .take(_roundSize))
            queue.details(q),
        ];
      }
      if (room.questions.isEmpty) {
        setState(() => failed = true);
        return;
      }
    }
    setState(() => room.begin(s.now()));
    timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      setState(() => room.advanceClock(s.now()));
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s, n = room.questions.length;
    final title = AppBar(
      title: Text(room.name, overflow: TextOverflow.ellipsis),
    );
    if (n == 0) {
      return Scaffold(
        appBar: title,
        body: failed
            ? c.list([const Text('Não foi possível abrir as questões.')])
            : const Center(child: CircularProgressIndicator()),
      );
    }
    if (room.done) {
      return Scaffold(
        appBar: title,
        body: c.list([
          c.heading('Resultado da turma'),
          c.panel([
            c.hint(
              room.anonymous
                  ? 'Modo anônimo · sem ranking'
                  : '${s.name} · única pessoa na sala',
            ),
            c.label('${room.score} de $n acertos'),
          ]),
          gap,
          c.action('Concluir', () => Navigator.pop(c)),
        ]),
      );
    }
    final index = room.index, d = room.questions[index];
    final options = Map<String, String>.from(d['options']);
    final locked = room.locked, choice = room.selected;
    final remaining = room.seconds > 0 ? room.next : null;

    return Scaffold(
      appBar: title,
      body: c.list([
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text('Questão ${index + 1} de $n', style: c.tt.titleSmall),
            Text(
              remaining == null
                  ? 'Anfitrião'
                  : _clock(
                      (remaining.difference(s.now()).inMilliseconds / 1000)
                          .ceil(),
                    ),
            ),
          ],
        ),
        gap,
        LinearProgressIndicator(value: (index + 1) / n),
        gap,
        c.hint(
          room.anonymous
              ? 'Anônima · apenas totais ao final'
              : 'Identificada · placar ao final',
        ),
        c.hint(d['source']),
        if (d['notice'] case final String notice) c.hint(notice),
        if (d['passage'] case final String text) ...[
          gap,
          c.panel([ExamText(text, style: c.tt.bodyMedium)]),
        ],
        gap,
        ExamText(d['prompt'], style: c.tt.titleMedium, figure: d['figure']),
        gap,
        for (final item in options.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              onPressed: locked
                  ? null
                  : () => setState(() => room.selected = item.key),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(14),
                minimumSize: const Size.fromHeight(52),
                disabledForegroundColor: c.colors.onSurface,
                backgroundColor: choice == item.key
                    ? c.colors.primaryContainer
                    : null,
              ),
              child: Row(
                children: [
                  Text(item.key),
                  gapX,
                  Expanded(child: Text(item.value, style: c.tt.bodyMedium)),
                  if (choice == item.key)
                    const Icon(Icons.radio_button_checked),
                ],
              ),
            ),
          ),
        c.action(
          locked ? 'Resposta enviada' : 'Confirmar resposta',
          choice == null || locked
              ? null
              : () => setState(() => room.confirm(s.now())),
        ),
        if (room.seconds == 0) ...[
          gap,
          c.action(
            index + 1 == n ? 'Encerrar rodada' : 'Avançar questão',
            () async {
              if (!room.locked &&
                  !await _confirm(
                    c,
                    'Avançar sem responder?',
                    'Esta questão contará como erro.',
                  )) {
                return;
              }
              if (mounted) setState(room.advance);
            },
            soft: true,
          ),
        ],
        gap,
        c.hint('As respostas da sala não entram no seu histórico.'),
      ]),
    );
  }
}

const _deckSize = 20;

class _Cards extends StatefulWidget {
  const _Cards({this.scope, this.subjects = const []});
  final InsightScope? scope;

  /// Matérias do objetivo; vazio mostra cartões de todas.
  final List<String> subjects;
  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  int i = 0, ok = 0;
  bool back = false;
  List<Map<String, dynamic>>? _deck;

  /// Sorteado uma vez por rodada, para caber numa revisão curta.
  List<Map<String, dynamic>> get deck => _deck ??= _draw();
  List<Map<String, dynamic>> _draw() {
    final scope = widget.scope, subjects = widget.subjects;
    final all = entries('FLASH').where(
      (card) => scope == null
          ? subjects.isEmpty || subjects.contains(card['subject'])
          : card['subject'] == scope.subjectKey &&
                (scope.topic == null || card['topic'] == scope.topic),
    );
    return (all.toList()..shuffle(context.s.random)).take(_deckSize).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    void vote(bool yes) {
      c.s.card(yes, subject: deck[i]['subject'], topic: deck[i]['topic']);
      setState(() {
        i++;
        if (yes) ok++;
        back = false;
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Flashcards')),
      body: c.list([
        if (deck.isEmpty)
          const Text('Sem cartões disponíveis para este assunto.')
        else if (i == deck.length) ...[
          c.heading('$ok de $i lembrados'),
          c.action(
            'Nova rodada',
            () => setState(() {
              _deck = null;
              i = 0;
              ok = 0;
            }),
          ),
        ] else ...[
          c.hint('Cartão ${i + 1} de ${deck.length}'),
          gap,
          InkWell(
            onTap: () => setState(() => back = !back),
            child: c.panel([
              c.hint(back ? 'VERSO' : 'FRENTE'),
              const SizedBox(height: 56),
              Text(
                deck[i][back ? 'b' : 'f'],
                style: c.tt.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 56),
              const Center(child: Text('Toque para virar')),
            ], color: c.colors.primaryContainer),
          ),
          Row(
            children: [
              Expanded(
                child: c.action(
                  'Não lembrei',
                  back ? () => vote(false) : null,
                  soft: true,
                ),
              ),
              gapX,
              Expanded(
                child: c.action('Lembrei', back ? () => vote(true) : null),
              ),
            ],
          ),
        ],
      ]),
    );
  }
}

/// Matérias do objetivo. Sem objetivo, as mais comuns em concursos.
List<String> _freeSubjects(BuildContext c) {
  final own = GoalScope.of(c).goal?.levels.keys.toList() ?? const <String>[];
  return own.isEmpty ? subjects : own;
}

class _Free extends StatefulWidget {
  const _Free({this.block});
  final StudyCalendarBlock? block;
  @override
  State<_Free> createState() => _FreeState();
}

class _FreeState extends State<_Free> {
  Timer? tick;
  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.s, ids = _freeSubjects(context);
    if (widget.block == null &&
        s.elapsed == 0 &&
        s.freeStart == null &&
        !ids.contains(s.freeSubject)) {
      s.freeSubject = ids.first;
    }
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.block == null ? 'Estudo livre' : _kind(widget.block!.activity),
        ),
      ),
      body: c.list([
        if (widget.block case final block?) ...[
          c.label(_blockTitle(c, block)),
          c.hint(_details(block)),
          c.hint('Use seu material de estudo e registre o tempo de leitura.'),
          gap,
        ],
        c.panel([
          gap,
          Text(
            _clock(s.elapsed),
            style: c.tt.headlineLarge,
            textAlign: TextAlign.center,
          ),
          gap,
          c.action(
            s.freeStart != null
                ? 'Pausar'
                : s.elapsed > 0
                ? 'Retomar'
                : 'Iniciar',
            () => s.change(() {
              if (s.freeStart == null) {
                s.resumeFree();
              } else {
                s.pauseFree();
              }
            }),
          ),
          gap,
          c.action(
            'Encerrar e registrar',
            s.elapsed < 1
                ? null
                : () {
                    s.finishFree();
                    c.message(
                      'Tempo registrado em ${GoalScope.of(c).subjectName(s.freeSubject)}',
                    );
                  },
            soft: true,
          ),
        ]),
        if (widget.block == null) ...[
          c.label('Matéria'),
          Wrap(
            spacing: 6,
            children: [
              for (final id in {
                ..._freeSubjects(c),
                if (s.elapsed > 0) s.freeSubject,
              })
                ChoiceChip(
                  label: Text(GoalScope.of(c).subjectName(id)),
                  selected: s.freeSubject == id,
                  onSelected: s.elapsed > 0 || s.freeStart != null
                      ? null
                      : (_) => s.change(() => s.freeSubject = id),
                ),
            ],
          ),
          gap,
        ],
        c.hint('A duração fica registrada por matéria nas estatísticas.'),
      ]),
    );
  }
}
