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
    final look = RitmoTokens.of(c);
    Widget tile(int i) => c.panel(
      [c.line(_icons[i], tools[i]['n'], tools[i]['d'], i: i)],
      tap: () => _tool(c, i),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    );
    final banner = c.panel(
      tap: () => _tool(c, 0, pick: true),
      color: look.highlight,
      radius: RitmoTokens.highlightRadius,
      padding: const EdgeInsets.all(20),
      [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Escolher o que estudar',
                    style: c.tt.titleLarge?.copyWith(color: look.onHighlight),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Matérias, assuntos e quantidade',
                    style: c.tt.bodyMedium?.copyWith(color: look.onHighlight),
                  ),
                ],
              ),
            ),
            gapX,
            Icon(Icons.arrow_forward, color: look.onHighlight),
          ],
        ),
      ],
    );
    if (isDesktop(c)) {
      final groups = [
        ('Quero praticar', [0, 3, 6]),
        ('Quero me testar', [1, 4]),
        ('Quero revisar', [5, 7, 2]),
      ];
      return DesktopPage(
        title: 'Praticar',
        body: ListView(
          children: [
            RiseIn(distance: 12, child: banner),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, group) in groups.indexed) ...[
                  if (index != 0) SizedBox(width: desktopPageInset(c) / 2),
                  Expanded(
                    child: RiseIn(
                      distance: 12,
                      order: index,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          c.label(group.$1),
                          for (final i in group.$2)
                            _PracticeDesktopTile(
                              icon: _icons[i],
                              tone: i,
                              title: tools[i]['n'],
                              subtitle: tools[i]['d'],
                              onTap: () => _tool(c, i),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            rule,
            gap,
            c.panel([
              c.line(
                Icons.history,
                'Histórico de respostas',
                'Consultar tentativas no banco',
              ),
            ], tap: () => c.push(const BankPracticeScreen(historyOnly: true))),
          ],
        ),
      );
    }
    return c.list([
      c.heading('Praticar'),
      banner,
      c.label('Quero praticar'),
      for (final i in [0, 3, 6]) tile(i),
      c.label('Quero me testar'),
      for (final i in [1, 4]) tile(i),
      c.label('Quero revisar'),
      for (final i in [5, 7, 2]) tile(i),
    ]);
  }
}

class _PracticeDesktopTile extends StatefulWidget {
  const _PracticeDesktopTile({
    required this.icon,
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final int tone;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  State<_PracticeDesktopTile> createState() => _PracticeDesktopTileState();
}

class _PracticeDesktopTileState extends State<_PracticeDesktopTile> {
  bool hovered = false;

  @override
  Widget build(BuildContext c) {
    final duration = Motion.of(c, Motion.fast);
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AppPanel(
        onTap: widget.onTap,
        child: Row(
          children: [
            AnimatedRotation(
              turns: hovered ? -4 / 360 : 0,
              duration: duration,
              curve: Motion.curve,
              child: c.iconBox(widget.icon, widget.tone),
            ),
            gapX,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title, style: c.tt.titleSmall),
                  c.hint(widget.subtitle),
                ],
              ),
            ),
            AnimatedSlide(
              offset: Offset(hovered ? 3 / 20 : 0, 0),
              duration: duration,
              curve: Motion.curve,
              child: Icon(
                Icons.chevron_right,
                size: 20,
                color: c.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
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

Future<void> _tool(BuildContext c, int i, {bool pick = false}) async {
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
      if (c.mounted) c.push(BankPracticeScreen(subjects: ids, pickFirst: pick));
    case 1:
      await _openMock(c);
    case 2:
      final goal = GoalScope.of(c).goal;
      final ids =
          goal == null ||
              goal.source == GoalOrigin.general && goal.levels.isEmpty
          ? null
          : goal.levels.isEmpty
          ? const <String>[]
          : await _bankSubjects(c);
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

const _deckSize = 20;

class _Cards extends StatefulWidget {
  const _Cards({this.scope, this.subjects});
  final InsightScope? scope;

  /// Matérias do objetivo; null permite cartões de todas.
  final List<String>? subjects;
  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  int i = 0, ok = 0;
  bool back = false;
  List<Map<String, dynamic>>? _deck;
  (String, String)? _selectedTopic;

  /// Sorteado uma vez por rodada, para caber numa revisão curta.
  List<Map<String, dynamic>> get deck => _deck ??= _draw();
  Iterable<Map<String, dynamic>> _availableCards() {
    final scope = widget.scope, subjects = widget.subjects;
    return entries('FLASH').where(
      (card) => scope == null
          ? subjects == null || subjects.contains(card['subject'])
          : card['subject'] == scope.subjectKey &&
                (scope.topic == null || card['topic'] == scope.topic),
    );
  }

  List<Map<String, dynamic>> _draw() {
    final all = _availableCards().where(
      (card) =>
          _selectedTopic == null ||
          _selectedTopic == (card['subject'], card['topic']),
    );
    return (all.toList()..shuffle(context.s.random)).take(_deckSize).toList();
  }

  void _restart() {
    _deck = null;
    i = 0;
    ok = 0;
    back = false;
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

    final cards = <Widget>[
      if (deck.isEmpty) ...[
        const Text(
          'Ainda não há cartões para esse assunto. Quer tentar questões?',
        ),
        c.action('Escolher matéria', () => _tool(c, 0, pick: true)),
      ] else if (i == deck.length) ...[
        c.heading('$ok de $i lembrados'),
        c.action('Nova rodada', () => setState(_restart)),
      ] else ...[
        c.hint('Cartão ${i + 1} de ${deck.length}'),
        gap,
        c.panel(
          [
            c.panelHint(back ? 'Verso' : 'Frente'),
            SizedBox(height: isDesktop(c) ? 96 : 56),
            Text(
              deck[i][back ? 'b' : 'f'],
              style: c.tt.titleLarge,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: isDesktop(c) ? 96 : 56),
            const Center(child: Text('Toque para virar')),
          ],
          color: c.colors.primaryContainer,
          tap: () => setState(() => back = !back),
        ),
        const SizedBox(height: 8),
        actionPair(
          c.action('Não lembrei', back ? () => vote(false) : null, soft: true),
          c.action('Lembrei', back ? () => vote(true) : null),
          gapX.width!,
        ),
      ],
    ];
    return _practicePage(c, 'Flashcards', cards, [
      if (isDesktop(c))
        c.panel([
          c.label('Revisão rápida'),
          if (widget.scope == null && _availableCards().isNotEmpty) ...[
            DropdownButtonFormField<(String, String)>(
              initialValue: _selectedTopic,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Assunto'),
              hint: const Text('Todos os assuntos'),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Todos os assuntos'),
                ),
                for (final topic in {
                  for (final card in _availableCards())
                    (card['subject'] as String, card['topic'] as String),
                })
                  DropdownMenuItem(
                    value: topic,
                    child: Text(
                      '${catalog['SUBJ'][topic.$1]?['n'] ?? topic.$1} · ${topic.$2}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (topic) => setState(() {
                _selectedTopic = topic;
                _restart();
              }),
            ),
            gap,
          ],
          SmoothProgress(deck.isEmpty ? 0 : i / deck.length),
          gap,
          Text('$ok lembrados · $i de ${deck.length} revisados'),
          gap,
          c.action(
            'Tentar questões',
            () => _tool(c, 0, pick: true),
            soft: true,
          ),
        ]),
    ]);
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
    return _practicePage(
      c,
      widget.block == null ? 'Estudo livre' : _kind(widget.block!.activity),
      [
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
      ],
      [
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
        if (isDesktop(c)) ...[
          gap,
          c.action(
            'Minha biblioteca',
            () => _library(c),
            soft: true,
            icon: Icons.menu_book_outlined,
          ),
        ],
      ],
    );
  }
}

Widget _practicePage(
  BuildContext c,
  String title,
  List<Widget> leading,
  List<Widget> trailing, {
  bool safeArea = false,
}) {
  if (!isDesktop(c)) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: safeArea
          ? SafeArea(child: c.list([...leading, ...trailing]))
          : c.list([...leading, ...trailing]),
    );
  }
  Widget column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );
  return Scaffold(
    body: DesktopPage(
      title: title,
      actions: _standaloneBack(c),
      body: ListView(
        children: [
          DesktopSplit(leading: column(leading), trailing: column(trailing)),
        ],
      ),
    ),
  );
}

// Uma tela aberta pelo navegador raiz não recebe o quadro com o botão Voltar.
List<Widget> _standaloneBack(BuildContext c) => [
  if (c
              .getInheritedWidgetOfExactType<DesktopNavigation>()
              ?.navigatorKey
              .currentState !=
          Navigator.of(c) &&
      Navigator.canPop(c))
    TextButton.icon(
      onPressed: () => Navigator.maybePop(c),
      icon: const Icon(Icons.arrow_back),
      label: const Text('Voltar'),
    ),
];
