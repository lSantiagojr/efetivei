part of 'screens.dart';

Future<bool> _confirm(BuildContext c, String title, String body) async =>
    await showAppDialog<bool>(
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
  await showAppBottomSheet<void>(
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
                  if (!await _confirm(
                        context,
                        'Usar perfil do Google?',
                        'O nome e a foto salvos poderão ser substituídos. As edições deste formulário serão descartadas.',
                      ) ||
                      !context.mounted) {
                    return;
                  }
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
                GoRouter.of(c).push('/amigos');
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

class _Stats extends StatelessWidget {
  const _Stats();

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s, goals = GoalScope.of(c);
    final times = s.studyTotals;
    return StatsScreen(
      footer: [
        const StudySuggestions(),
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
      ],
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
      () => openGoalForm(c, startWithPdf: goal != null),
      icon: Icons.upload_file,
    ),
  ]);
});

void _library(BuildContext c) => c.push<void>(const MaterialsScreen());
