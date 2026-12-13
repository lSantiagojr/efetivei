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
    final step = c.s.count('step') % 10;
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
                      'Continuar Português',
                      style: c.tt.titleSmall?.copyWith(color: c.colors.primary),
                    ),
                    c.hint('Crase · questão ${step + 1} de 10'),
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

Future<void> _tool(BuildContext c, int i) async {
  final title = entries('TOOLS')[i]['n'] as String;
  final qs = entries('QUESTIONS');
  // Simulado e provas por banca dependem do objetivo; sem ele, modo Geral.
  final needs = switch (i) {
    1 => (const [GoalField.board, GoalField.subjects], 'o simulado'),
    4 => (const [GoalField.board], 'as provas da sua banca'),
    _ => null,
  };
  if (needs != null && !await ensureGoal(c, needs.$1, needs.$2)) return;
  if (!c.mounted) return;
  final goals = GoalScope.of(c), goal = goals.goal;
  final board = goal?.boardLabel ?? generalBoard;
  switch (i) {
    case 0:
      c.push(
        _Quiz(
          title: 'Treino · Crase',
          ids: List.generate(10, (i) => i % 3),
          training: true,
        ),
      );
    case 1:
      c.page(
        title,
        (c) => c.list([
          c.panel([
            c.hint('SIMULADO COMPLETO'),
            c.label(goal?.title ?? 'Simulado $generalBoard'),
            const Text('60 questões · 3 horas · gabarito ao finalizar'),
            gap,
            c.hint('Demonstração com 6 questões fictícias em 12 minutos.'),
          ]),
          c.label('Matérias'),
          Text(
            goal == null || goal.levels.isEmpty
                ? 'Matérias comuns: Português, Raciocínio lógico e Informática'
                : goal.levels.keys.map(goals.subjectName).join(', '),
          ),
          gap,
          c.action(
            'Experimentar a prova',
            () => c.push(
              _Quiz(
                title: title,
                ids: List.generate(qs.length, (i) => i),
                exam: true,
              ),
            ),
            icon: Icons.timer_outlined,
          ),
        ]),
      );
    case 2:
      c.push(const _Cards());
    case 3:
      _workshop(c);
    case 4:
      c.page(
        title,
        (c) => c.list([
          c.hint('Provas ilustrativas · questões fictícias'),
          for (final (index, name) in [
            'Prova ilustrativa A',
            'Prova ilustrativa B',
            'Prova ilustrativa C',
          ].indexed)
            c.line(
              Icons.description_outlined,
              name,
              'Estilo $board · 6 exemplos',
              i: 4,
              tap: () => c.push(
                _Quiz(
                  title: name,
                  ids: List.generate(qs.length, (j) => (j + index) % qs.length),
                ),
              ),
            ),
        ]),
      );
    case 5:
    case 7:
      c.page(title, (c) {
        final ids = c.s.ids(i == 5 ? 'errors' : 'favorites');
        return c.list([
          c.hint(
            i == 5
                ? 'Uma resposta correta nesta revisão retira a questão do caderno.'
                : 'Marque a estrela no treino para guardar uma questão.',
          ),
          gap,
          if (ids.isEmpty)
            const Text('Nenhuma questão por enquanto.')
          else
            c.action(
              'Revisar ${ids.length} questões',
              () => c.push(_Quiz(title: title, ids: ids)),
            ),
          for (final id in ids) ...[
            c.line(
              _icons[i],
              qs[id]['tp'],
              qs[id]['e'],
              i: i,
              tap: () => c.push(_Quiz(title: title, ids: [id])),
            ),
            rule,
          ],
        ]);
      });
    case 6:
      c.push(const _Free());
  }
}

class _Quiz extends StatefulWidget {
  const _Quiz({
    required this.title,
    required this.ids,
    this.exam = false,
    this.training = false,
    this.room,
  });
  final List<int> ids;
  final String title;
  final bool exam, training;
  final Room? room;
  @override
  State<_Quiz> createState() => _QuizState();
}

class _QuizState extends State<_Quiz> {
  int step = 0, points = 0;
  int? chosen;
  bool answered = false, initialized = false;
  DateTime? end;
  Timer? timer;
  final results = <int>[];
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    final s = context.s;
    if (widget.training) {
      step = s.count('step') % 10;
      points = step == 0 ? 0 : s.count('trainingScore');
    }
    if (widget.exam) {
      end = s.now().add(const Duration(minutes: 12));
    }
    final room = widget.room;
    room?.begin(s.now());
    if (end != null || room != null) {
      timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (!mounted) return;
        setState(() {
          room?.advanceClock(s.now());
          if (end != null && !s.now().isBefore(end!)) step = widget.ids.length;
        });
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s, room = widget.room, n = widget.ids.length;
    final index = room?.index ?? step;
    final title = AppBar(
      title: Text(widget.title, overflow: TextOverflow.ellipsis),
    );
    if (index >= n) {
      final group = room == null
          ? 0
          : room.score +
                List.generate(
                  room.members.length,
                  (i) => (4 + i * 3) % (n + 1),
                ).fold<int>(0, (a, b) => a + b);
      return Scaffold(
        appBar: title,
        body: c.list([
          c.heading(room == null ? 'Resultado' : 'Resultado da turma'),
          if (room == null) ...[
            c.panel([
              Text('$points de $n acertos', style: c.tt.headlineSmall),
              if (widget.exam) c.hint('Sem resposta · ${n - results.length}'),
            ]),
            if (widget.exam)
              for (final (i, id) in widget.ids.indexed)
                c.line(
                  i < results.length &&
                          results[i] == entries('QUESTIONS')[id]['ok']
                      ? Icons.check
                      : Icons.close,
                  'Questão ${i + 1} · gabarito ${"ABCDE"[entries("QUESTIONS")[id]["ok"]]}',
                  entries('QUESTIONS')[id]['x'],
                ),
          ] else if (room.anonymous)
            c.panel([
              c.hint('Modo anônimo · sem ranking'),
              c.label('$group acertos'),
              Text('${n * (room.members.length + 1) - group} erros'),
            ])
          else ...[
            c.label('Você · ${room.score} / $n'),
            for (final (i, name) in room.members.indexed)
              c.line(
                Icons.person_outline,
                name,
                '${(4 + i * 3) % (n + 1)} / $n acertos',
              ),
          ],
          gap,
          c.action('Concluir', () => Navigator.pop(c)),
        ]),
      );
    }
    final id = widget.ids[index],
        q = entries('QUESTIONS')[id],
        key = q['ok'] as int;
    final locked = room?.locked ?? answered,
        choice = room == null ? chosen : room.selected;
    final remaining = room != null && room.seconds > 0 ? room.next : end;
    void next() {
      chosen = null;
      answered = false;
      step++;
    }

    void confirm() {
      setState(() {
        if (room != null) {
          room.confirm(s.now());
          return;
        }
        if (answered) {
          next();
          return;
        }
        if (end != null && !s.now().isBefore(end!)) {
          step = n;
          return;
        }
        results.add(chosen!);
        if (chosen == key) points++;
        s.answer(id, chosen == key, step: widget.training ? index + 1 : null);
        if (widget.training) s.update({'trainingScore': points});
        if (widget.exam) {
          next();
        } else {
          answered = true;
        }
      });
    }

    return Scaffold(
      appBar: title,
      body: c.list([
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text('Questão ${index + 1} de $n', style: c.tt.titleSmall),
            if (remaining != null)
              Text(
                _clock(
                  (remaining.difference(s.now()).inMilliseconds / 1000).ceil(),
                ),
              )
            else if (room != null)
              const Text('Anfitrião'),
          ],
        ),
        gap,
        LinearProgressIndicator(value: (index + 1) / n),
        gap,
        c.hint(
          room == null
              ? q['src']
              : room.anonymous
              ? 'Anônima · apenas totais ao final'
              : 'Identificada · placar ao final',
        ),
        gap,
        Text(q['e'], style: c.tt.titleMedium),
        gap,
        for (final (j, option) in (q['a'] as List).indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              onPressed: locked
                  ? null
                  : () => setState(() {
                      if (room != null) {
                        room.selected = j;
                      } else {
                        chosen = j;
                      }
                    }),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(14),
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                disabledForegroundColor: c.colors.onSurface,
                foregroundColor: c.colors.onSurface,
                backgroundColor: answered && j == key
                    ? c.tone(2).withValues(alpha: .12)
                    : choice == j
                    ? c.colors.primaryContainer
                    : c.colors.surfaceContainerLow,
                side: BorderSide(
                  color: j == choice
                      ? c.colors.primary
                      : c.colors.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  Text('ABCDE'[j]),
                  gapX,
                  Expanded(child: Text(option, style: c.tt.bodyMedium)),
                  if (answered && j == key)
                    const Icon(Icons.check)
                  else if (answered && choice == j)
                    const Icon(Icons.close),
                ],
              ),
            ),
          ),
        if (answered)
          c.panel([
            Text(
              chosen == key ? 'Resposta correta' : 'Gabarito · ${"ABCDE"[key]}',
              style: c.tt.titleMedium,
            ),
            gap,
            Text(q['x']),
          ]),
        Row(
          children: [
            if (room == null)
              IconButton(
                tooltip: 'Favoritar questão',
                onPressed: () => s.favorite(id),
                icon: Icon(
                  s.ids('favorites').contains(id)
                      ? Icons.star
                      : Icons.star_border,
                ),
              ),
            Expanded(
              child: c.action(
                locked && room != null
                    ? 'Resposta enviada'
                    : answered
                    ? (index + 1 == n ? 'Ver resultado' : 'Próxima questão')
                    : 'Confirmar resposta',
                choice == null || locked && room != null ? null : confirm,
              ),
            ),
          ],
        ),
        if (room != null && room.seconds == 0) ...[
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
        c.hint('Banco de demonstração · questões podem se repetir.'),
      ]),
    );
  }
}

class _Cards extends StatefulWidget {
  const _Cards();
  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  int i = 0, ok = 0;
  bool back = false;
  @override
  Widget build(BuildContext context) {
    final c = context, deck = entries('FLASH');
    void vote(bool yes) {
      c.s.card(yes);
      setState(() {
        i++;
        if (yes) ok++;
        back = false;
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Flashcards')),
      body: c.list([
        if (i == deck.length) ...[
          c.heading('$ok de $i lembrados'),
          c.action(
            'Revisar novamente',
            () => setState(() {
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

class _Free extends StatefulWidget {
  const _Free();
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
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s;
    return Scaffold(
      appBar: AppBar(title: const Text('Estudo livre')),
      body: c.list([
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
                s.freeStart = s.now();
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
                    c.message('Tempo registrado em ${_subject(s.freeSubject)}');
                  },
            soft: true,
          ),
        ]),
        c.label('Matéria'),
        Wrap(
          spacing: 6,
          children: [
            for (final id in subjects)
              ChoiceChip(
                label: Text(_subject(id)),
                selected: s.freeSubject == id,
                onSelected: s.elapsed > 0 || s.freeStart != null
                    ? null
                    : (_) => s.change(() => s.freeSubject = id),
              ),
          ],
        ),
        gap,
        c.hint('A duração fica registrada por matéria nas estatísticas.'),
      ]),
    );
  }
}
