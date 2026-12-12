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
          20,
          0,
          20,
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
          padding: const EdgeInsets.all(18),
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
              'PDF e busca',
              tap: () => open(_edital),
            ),
            c.line(
              Icons.folder_outlined,
              'Materiais',
              'Biblioteca e acesso',
              tap: () => open(_library),
              i: 2,
            ),
            c.line(
              Icons.replay,
              'Caderno de erros',
              '${s.ids("errors").length} para revisar',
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
            gap,
            c.hint(
              '${s.studied} min hoje · ${s.ids("favorites").length} favoritas',
            ),
          ],
        ),
      ),
    );
  }
}

void _stats(BuildContext c) => c.page('Estatísticas', (c) {
  final s = c.s, answers = s.count('answers'), right = s.count('correct');
  return c.list([
    c.panel([
      c.hint('QUESTÕES RESPONDIDAS'),
      c.heading('$right de $answers acertos'),
      LinearProgressIndicator(value: answers == 0 ? 0 : right / answers),
    ]),
    c.label('Memorização'),
    c.line(
      Icons.copy,
      'Flashcards',
      '${s.count("remembered")} de ${s.count("cards")} lembrados',
      i: 2,
    ),
    c.label('Estudo livre'),
    for (final id in subjects)
      c.line(
        Icons.timer_outlined,
        _subject(id),
        _clock(s.count('free.$id')),
        i: subjects.indexOf(id),
      ),
  ]);
});
Future<XFile?> _file(BuildContext c) async {
  try {
    return await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          mimeTypes: ['application/pdf'],
        ),
      ],
    );
  } on Exception {
    if (c.mounted) c.message('Não foi possível abrir o seletor de arquivos.');
    return null;
  }
}

void _edital(BuildContext c) {
  String search = '';
  final items = [
    'Inscrições e isenção · página 3',
    'Português e redação · página 12',
    'Direito Administrativo · página 15',
    'Prova objetiva · página 18',
  ];
  c.page(
    'Meu edital',
    (c) => StatefulBuilder(
      builder: (c, update) => c.list([
        c.action('Escolher edital em PDF', () async {
          final f = await _file(c);
          if (f != null && c.mounted) c.s.update({'edital': f.name});
        }, icon: Icons.upload_file),
        gap,
        if (c.s.text('edital').isNotEmpty)
          Text('Selecionado: ${c.s.text("edital")}'),
        c.label('Índice de exemplo'),
        c.hint(
          'A busca usa os tópicos de demonstração. O PDF escolhido ainda não é indexado.',
        ),
        gap,
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Pesquisar no exemplo',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => update(() => search = v.toLowerCase()),
        ),
        for (final item in items.where((x) => x.toLowerCase().contains(search)))
          c.line(
            Icons.description_outlined,
            item.split(' · ').first,
            item.split(' · ').last,
          ),
        if (!items.any((x) => x.toLowerCase().contains(search)))
          const Text('Nenhum resultado.'),
      ]),
    ),
  );
}

void _library(BuildContext c) => c.page('Materiais', (c) {
  final s = c.s;
  return c.list([
    c.panel([
      c.hint(
        'Simulação do Drive · os arquivos e as permissões não são enviados. A lista de teste é descartada ao fechar o aplicativo.',
      ),
    ], color: c.colors.primaryContainer),
    c.action('Adicionar PDF', () async {
      final f = await _file(c);
      if (f != null) {
        s.change(() => s.materials.insert(0, MaterialFile(f.name)));
      }
    }, icon: Icons.add),
    c.label('Minha biblioteca'),
    for (final file in s.materials)
      c.line(
        Icons.picture_as_pdf_outlined,
        file.title,
        '${file.cloud ? "Drive" : "Neste aparelho"} · ${file.readers.isEmpty ? "Privado" : file.readers.join(", ")}',
        tap: () => _permissions(c, file),
      ),
    c.label('Compartilhados comigo'),
    c.line(
      Icons.book_outlined,
      'Mapa de revisão',
      'Bia · somente leitura',
      i: 2,
      tap: () => c.message('Exemplo de link compartilhado do Drive.'),
    ),
  ]);
});
void _permissions(BuildContext c, MaterialFile file) {
  final selected = {...file.readers}, s = c.s;
  showModalBottomSheet<void>(
    context: c,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            c.heading('Acesso ao material'),
            Text(file.title),
            gap,
            c.hint('Simulação local · desmarque para revogar a leitura.'),
            if (file.cloud)
              for (final name in s.friends)
                CheckboxListTile(
                  title: Text(name),
                  value: selected.contains(name),
                  onChanged: (v) => set(() {
                    if (v == true) {
                      selected.add(name);
                    } else {
                      selected.remove(name);
                    }
                  }),
                ),
            gap,
            c.action(
              file.cloud ? 'Salvar acesso' : 'Simular envio ao Drive',
              () {
                if (!file.cloud) {
                  s.change(() => file.cloud = true);
                  set(() {});
                  return;
                }
                s.change(() {
                  file.readers
                    ..clear()
                    ..addAll(selected);
                });
                Navigator.pop(c);
              },
            ),
          ],
        ),
      ),
    ),
  );
}
