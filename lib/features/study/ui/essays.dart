part of 'screens.dart';

void _workshop(BuildContext c) => c.push(
  Builder(
    builder: (c) {
      final s = c.s;
      return _practicePage(
        c,
        'Oficina de redação',
        [
          c.panel([
            c.panelHint('Prática individual'),
            c.label('Escreva do zero'),
            const Text('Leia os textos de apoio antes de iniciar o relógio.'),
            gap,
            if (isDesktop(c))
              const _DesktopWorkshopAction()
            else
              c.action(
                s.solo == null ? 'Sortear tema' : 'Retomar redação',
                () => c.push(_EssayView(s.startEssay())),
                icon: Icons.arrow_forward,
              ),
          ], color: c.colors.primaryContainer),
          c.line(
            Icons.edit_outlined,
            'Complete o texto',
            'Desenvolva um argumento · 1 parágrafo',
            tap: () => c.push(const _Complete()),
          ),
        ],
        [
          if (isDesktop(c)) ...[
            Icon(Icons.edit_note_outlined, size: 48, color: c.colors.primary),
            c.label('Da tese ao argumento'),
            const Text(
              'Mostre uma consequência, dê um exemplo e conecte os dois à sua tese.',
            ),
            gap,
          ] else
            rule,
          c.label('Em grupo'),
          c.action('Abrir Salas para acessar ou agendar', () {
            final router = GoRouter.of(c);
            Navigator.pop(c);
            router.go('/salas');
          }, soft: true),
          gap,
          c.hint(
            isDesktop(c)
                ? 'Temas reais trazem a prova de origem; os outros foram escritos para treino. O rascunho e o arquivo ficam somente neste dispositivo.'
                : 'Temas reais trazem a prova de origem; os outros foram escritos para treino. O tempo e a foto da redação somem ao fechar o app.',
          ),
        ],
        safeArea: true,
      );
    },
  ),
);

class _Complete extends StatefulWidget {
  const _Complete();
  @override
  State<_Complete> createState() => _CompleteState();
}

class _CompleteState extends State<_Complete> {
  String? draft;
  final checked = <int>{};
  @override
  Widget build(BuildContext context) {
    final c = context;
    draft ??= c.s.text('draft');
    return _practicePage(
      c,
      'Complete o texto',
      [
        c.hint('Desenvolvimento · inclusão digital'),
        c.heading('Da tese ao argumento'),
        c.panel([
          c.label('Introdução fornecida'),
          const Text(
            'A digitalização dos serviços públicos reduziu filas, mas criou uma barreira para quem não tem acesso à internet. Para garantir atendimento universal, o poder público precisa combinar serviços digitais e presenciais.',
          ),
        ]),
        c.label('Escreva o próximo parágrafo'),
        c.hint(
          'Mostre uma consequência dessa barreira. Use um exemplo e explique como ele sustenta a tese.',
        ),
        gap,
        TextFormField(
          initialValue: draft,
          maxLines: 7,
          maxLength: 2500,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Por exemplo, ao agendar uma consulta…',
          ),
          onChanged: (v) => setState(() => draft = v),
        ),
        c.action('Guardar rascunho', () {
          c.s.update({'draft': draft});
          c.message('Rascunho salvo neste aparelho.');
        }),
      ],
      [
        c.label('Revise seu argumento'),
        for (final (i, t) in [
          'Expliquei uma consequência',
          'Dei um exemplo concreto',
          'Conectei o exemplo à tese',
        ].indexed)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: checked.contains(i),
            title: Text(t),
            onChanged: (v) => setState(() {
              if (v == true) {
                checked.add(i);
              } else {
                checked.remove(i);
              }
            }),
          ),
        const ExpansionTile(
          title: Text('Ver exemplo'),
          children: [
            Text(
              'Quando uma consulta só pode ser marcada por aplicativo, quem não tem internet depende de terceiros. Um morador da zona rural pode precisar viajar apenas para conseguir sinal. Manter o agendamento presencial evita que a economia de tempo de alguns se transforme em custo para outros.',
            ),
          ],
        ),
      ],
    );
  }
}

class _EssayView extends StatefulWidget {
  const _EssayView(this.essay, {this.room});
  final Essay essay;
  final Room? room;
  @override
  State<_EssayView> createState() => _EssayViewState();
}

class _EssayViewState extends State<_EssayView> {
  late Essay e = widget.essay;
  Timer? tick;
  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!e.saved) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (isDesktop(context)) {
      return _DesktopEssay(
        essay: e,
        room: widget.room,
        onRedraw: (next) => setState(() => e = next),
      );
    }
    final c = context,
        s = c.s,
        now = s.now(),
        solo = widget.room == null,
        topic = entries('TEMAS')[e.topic],
        texts = (topic['tx'] as List);
    final latePhoto = e.end != null && !now.isBefore(e.end!);
    final deadline = latePhoto ? e.limit : e.end;
    final left = deadline == null
        ? e.minutes * 60
        : (deadline.difference(now).inMilliseconds / 1000).ceil();
    final closed = !solo && e.expired(now);
    final prompt =
        'Transcreva a redação em anexo, indicando trechos ilegíveis. Analise tese, argumentação, coesão e norma-padrão. Cite três melhorias e não atribua nota oficial.\n\nTema: ${topic["t"]}\n\n${texts.map((t) => t["p"]).join("\n\n")}';
    Future<void> attach(ImageSource src) async {
      final photo = await _image(c, src);
      if (photo != null && mounted && (solo || !e.expired(s.now()))) {
        s.change(() => e.image = photo);
      }
    }

    final timer = c.panel([
      c.hint(
        e.saved
            ? 'Foto guardada'
            : latePhoto && !solo
            ? 'Entrega da foto'
            : 'Tempo de escrita',
      ),
      c.heading(
        e.saved
            ? 'Privada'
            : closed || solo && latePhoto
            ? 'Encerrado'
            : _clock(left),
      ),
      if (solo && e.end == null)
        c.action(
          'Iniciar tempo',
          () => setState(() => e.start(s.now())),
          icon: Icons.timer_outlined,
        ),
    ], color: c.colors.primaryContainer);
    final reading = <Widget>[
      c.hint(solo ? 'Tema sorteado' : 'Tema da turma'),
      c.label(topic['t']),
      if (topic['prova'] case final String exam)
        c.hint('Tema real · ${topic['banca']} · $exam'),
      const Text(
        'Produza no papel um texto dissertativo-argumentativo de 20 a 30 linhas.',
      ),
      if (topic['comando'] case final String command) ...[
        gap,
        Text(command, style: c.tt.bodyLarge),
      ],
      gap,
      for (final text in texts)
        c.panel([
          Text(text['h'], style: c.tt.titleMedium),
          gap,
          Text(text['p']),
        ]),
    ];
    final photo = <Widget>[
      const SizedBox(height: 12),
      c.label('Foto da folha'),
      if (e.image != null) Image.memory(e.image!, height: 240),
      if (!e.saved && !closed) ...[
        c.line(
          Icons.photo_camera_outlined,
          'Fotografar',
          'Usar câmera',
          tap: () => attach(ImageSource.camera),
        ),
        c.line(
          Icons.photo_library_outlined,
          'Anexar foto',
          'Escolher da galeria',
          tap: () => attach(ImageSource.gallery),
        ),
        if (!solo) ...[
          c.hint(
            'Até 5 minutos após a escrita, respeitando o prazo da sala. A foto não é enviada.',
          ),
          gap,
          c.action(
            'Guardar para a sala',
            e.image == null
                ? null
                : () {
                    if (!e.expired(s.now())) s.change(() => e.saved = true);
                  },
          ),
        ],
      ],
      gap,
      c.hint(
        'A foto é descartada ao encerrar o aplicativo. Para revisão externa, copie o texto e anexe a imagem manualmente, sem dados pessoais.',
      ),
      gap,
      c.action(
        'Copiar prompt de correção',
        () async {
          await Clipboard.setData(ClipboardData(text: prompt));
          if (c.mounted) c.message('Prompt copiado.');
        },
        soft: true,
        icon: Icons.copy,
      ),
      if (solo)
        TextButton(
          onPressed: () async {
            if (!await _confirm(
              c,
              'Sortear outro tema?',
              'O tempo e a foto desta proposta serão descartados.',
            )) {
              return;
            }
            if (!mounted) return;
            final next = Essay(
              (e.topic + 1 + s.random.nextInt(entries('TEMAS').length - 1)) %
                  entries('TEMAS').length,
              60,
            );
            s.change(() {
              e = next;
              s.solo = next;
            });
          },
          child: const Text('Sortear outro tema'),
        ),
    ];
    final title = solo ? 'Redação individual' : 'Redação em sala';
    return _practicePage(c, title, [timer, ...reading], photo);
  }
}
