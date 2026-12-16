part of 'screens.dart';

Future<bool> _confirm(BuildContext c, String title, String body) async =>
    await showDialog<bool>(
      context: c,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    ) ??
    false;
Future<void> _appearance(BuildContext c) async {
  final s = c.s;
  final result = await c.push<Appearance>(
    AppearanceScreen(initial: s.appearance),
  );
  if (result != null) s.style(result);
}

Future<void> _profile(BuildContext c) async {
  final s = c.s;
  var name = s.name;
  var image = s.avatar;
  await showModalBottomSheet<void>(
    context: c,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (context, refresh) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          RitmoTokens.pageInset,
          0,
          RitmoTokens.pageInset,
          MediaQuery.viewInsetsOf(context).bottom + 28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            context.heading('Perfil'),
            Row(
              children: [
                _avatar(image, 68),
                gapX,
                Expanded(
                  child: context.action('Escolher foto', () async {
                    final data = await _image(context, ImageSource.gallery);
                    if (data != null && context.mounted) {
                      refresh(() => image = data);
                    }
                  }, soft: true),
                ),
                if (image != null)
                  IconButton(
                    tooltip: 'Remover foto',
                    onPressed: () => refresh(() => image = null),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            if (context.account?.name != null)
              TextButton.icon(
                onPressed: () async {
                  final account = context.account!;
                  final s2 = context.s;
                  Navigator.pop(context);
                  await adoptAccountProfile(s2, account, force: true);
                },
                icon: const Icon(Icons.sync),
                label: const Text('Usar nome e foto do Google'),
              ),
            gap,
            TextFormField(
              initialValue: name,
              maxLength: 30,
              decoration: const InputDecoration(
                labelText: 'Nome',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => name = value,
            ),
            context.hint(
              "Flashcards · ${s.count('remembered')} de ${s.count('cards')} lembrados",
            ),
            gap,
            context.line(
              Icons.palette_outlined,
              'Personalizar aparência',
              s.appearance.tone.label,
              tap: () => _appearance(context),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Modo escuro'),
              value: context.s.appearance.dark,
              onChanged: (v) => s.style(s.appearance.copyWith(dark: v)),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.account_circle_outlined),
              title: const Text('Minha conta'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push<void>(const AccountScreen()),
            ),
            gap,
            context.action('Salvar perfil', () {
              s.profile(name, image);
              Navigator.pop(context);
            }),
          ],
        ),
      ),
    ),
  );
}

class _Menu extends StatelessWidget {
  const _Menu();
  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s;
    void open(void Function(BuildContext) action) {
      final root = Scaffold.of(c).context;
      Navigator.pop(c);
      action(root);
    }

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(RitmoTokens.pageInset),
          children: [
            Row(
              children: [
                _avatar(s.avatar, 48),
                gapX,
                Expanded(child: Text(s.name, style: c.tt.titleMedium)),
                IconButton(
                  tooltip: 'Fechar',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(c),
                ),
              ],
            ),
            gap,
            c.hint(GoalScope.of(c).goal?.title ?? 'Sem objetivo definido'),
            gap,
            rule,
            c.line(
              Icons.person_outline,
              'Perfil',
              'Nome e foto',
              tap: () => open(_profile),
            ),
            c.line(
              Icons.flag_outlined,
              'Meu objetivo',
              'Concurso, banca e matérias',
              tap: () => open(openGoalForm),
            ),
            c.line(
              Icons.description_outlined,
              'Meu edital',
              'Cargo, prova e matérias',
              tap: () => open(_edital),
            ),
            c.line(
              Icons.folder_outlined,
              'Materiais',
              'Biblioteca em PDF',
              tap: () => open(_library),
              i: 2,
            ),
            c.line(
              Icons.replay,
              'Caderno de erros',
              'Revisar respostas do banco',
              i: 5,
              tap: () => open((x) => _tool(x, 5)),
            ),
            c.line(
              Icons.bar_chart,
              'Estatísticas',
              'Progresso por matéria',
              i: 3,
              tap: () => open(_stats),
            ),
            c.line(
              Icons.people_outline,
              'Amigos',
              'Convites e salas',
              tap: () {
                Navigator.pop(c);
                GoRouter.of(c).go('/salas');
              },
            ),
            c.line(
              Icons.palette_outlined,
              'Personalização',
              s.appearance.tone.label,
              i: 1,
              tap: () => open(_appearance),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Modo escuro'),
              value: s.appearance.dark,
              onChanged: (v) => s.style(s.appearance.copyWith(dark: v)),
            ),
            rule,
            if (s.minutesToday > 0) ...[
              gap,
              c.hint('Estudo cronometrado hoje · ${s.minutesToday} min'),
            ],
          ],
        ),
      ),
    );
  }
}

void _stats(BuildContext c) => c.push(const _Stats());

class _Stats extends StatefulWidget {
  const _Stats();
  @override
  State<_Stats> createState() => _StatsState();
}

class _StatsState extends State<_Stats> {
  bool loading = false, loaded = false, failed = false;

  /// Acertos e respostas por matéria, com o nome usado no banco.
  Map<String, ({int right, int total})> bySubject = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loading && !loaded && !failed) _load();
  }

  Future<void> _load() async {
    loading = true;
    final result = await context.s.registry.run('practice.open', true);
    if (!mounted) return;
    setState(() {
      loading = false;
      if (result case ActionSuccess(:final PracticeSnapshot value)) {
        loaded = true;
        for (final a in value.attempts) {
          // Questão deixada em branco no simulado não é resposta.
          if (a.selected.isEmpty) continue;
          final name = value.byId[a.questionId]?.subjectLabel ?? 'Outras';
          final (:right, :total) = bySubject[name] ?? (right: 0, total: 0);
          bySubject[name] = (
            right: right + (a.selected == a.expected ? 1 : 0),
            total: total + 1,
          );
        }
      } else {
        failed = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s, goals = GoalScope.of(c);
    final (:right, :total) = bySubject.values.fold((
      right: 0,
      total: 0,
    ), (sum, e) => (right: sum.right + e.right, total: sum.total + e.total));
    final names = bySubject.keys.toList()..sort();
    final times = s.studyTotals;
    return Scaffold(
      appBar: AppBar(title: const Text('Estatísticas')),
      body: SafeArea(
        child: c.list([
          const StudySuggestions(),
          c.label('Questões respondidas'),
          if (failed)
            c.hint('Não foi possível carregar suas respostas.')
          else if (!loaded)
            const LinearProgressIndicator()
          else if (total == 0)
            c.hint('Nenhuma ainda. Treinos e simulados aparecem aqui.')
          else ...[
            c.panel([
              c.heading('$right de $total acertos'),
              SmoothProgress(right / total),
            ]),
            for (final (i, name) in names.indexed)
              c.line(
                Icons.menu_book_outlined,
                name,
                '${bySubject[name]!.right} de ${bySubject[name]!.total} acertos',
                i: i,
              ),
          ],
          c.label('Flashcards'),
          c.hint(
            s.count('cards') == 0
                ? 'Nenhum cartão revisado ainda.'
                : '${s.count('remembered')} de ${s.count('cards')} lembrados',
          ),
          c.label('Estudo livre'),
          if (times.isEmpty) c.hint('Nenhum tempo registrado ainda.'),
          for (final (i, MapEntry(:key, :value)) in times.entries.indexed)
            c.line(
              Icons.timer_outlined,
              goals.subjectName(key),
              _clock(value),
              i: i,
            ),
        ]),
      ),
    );
  }
}

void _edital(BuildContext c) => c.page('Meu edital', (c) {
  final goals = GoalScope.of(c), goal = goals.goal;
  final date = goal?.examDate;
  return c.list([
    if (goal == null)
      c.hint(
        'Nenhum concurso definido. Envie o PDF do edital ou escolha um concurso do catálogo.',
      )
    else ...[
      c.panel([
        c.label(goal.title),
        c.hint('Banca: ${goal.board ?? "não informada"}'),
        c.hint(
          date == null
              ? 'Prova sem data definida'
              : 'Prova em ${_date(date)}/${date.year}',
        ),
      ], color: c.colors.primaryContainer),
      c.label('Matérias'),
      if (goal.levels.isEmpty) c.hint('Nenhuma matéria escolhida.'),
      for (final (i, MapEntry(:key, :value)) in goal.levels.entries.indexed)
        c.line(
          Icons.menu_book_outlined,
          goals.subjectName(key),
          value.label,
          i: i,
        ),
    ],
    gap,
    c.action(
      goal == null ? 'Definir concurso ou enviar PDF' : 'Trocar ou enviar PDF',
      () => openGoalForm(c),
      icon: Icons.upload_file,
    ),
  ]);
});

void _library(BuildContext c) => c.page(
  'Materiais',
  (c) => c.list([
    c.action('Adicionar PDF', null, icon: Icons.add),
    gap,
    c.hint('Guardar e compartilhar PDFs ainda não está disponível.'),
    c.label('Minha biblioteca'),
    c.hint('Nenhum material adicionado.'),
    c.label('Compartilhados comigo'),
    c.hint('Nenhum material compartilhado.'),
  ]),
);
