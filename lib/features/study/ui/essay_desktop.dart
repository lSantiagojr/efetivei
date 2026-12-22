part of 'screens.dart';

class _DesktopWorkshopAction extends StatefulWidget {
  const _DesktopWorkshopAction();

  @override
  State<_DesktopWorkshopAction> createState() => _DesktopWorkshopActionState();
}

class _DesktopWorkshopActionState extends State<_DesktopWorkshopAction> {
  String? profile;
  int? topic;
  bool loading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = context.s.essayProfile();
    if (profile == current) return;
    profile = current;
    loading = true;
    topic = null;
    unawaited(readTopic());
  }

  Future<void> readTopic() async {
    final session = context.s;
    final requested = profile!;
    final result = await session.registry.run(
      'essay.read',
      essayKey(requested, 'solo', null),
    );
    if (!mounted || profile != requested) return;
    final saved = result is ActionSuccess && result.value is String
        ? int.tryParse(result.value as String)
        : null;
    setState(() {
      loading = false;
      topic = saved != null && saved >= 0 && saved < entries('TEMAS').length
          ? saved
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = context.s;
    return context.action(
      topic == null && session.solo == null
          ? 'Sortear tema'
          : 'Retomar redação',
      loading
          ? null
          : () async {
              if (topic != null) session.solo = Essay(topic!, 60);
              await context.push(_EssayView(session.startEssay()));
              if (mounted) unawaited(readTopic());
            },
      icon: Icons.arrow_forward,
    );
  }
}

class _DesktopEssay extends StatefulWidget {
  const _DesktopEssay({required this.essay, this.room, required this.onRedraw});
  final Essay essay;
  final Room? room;
  final ValueChanged<Essay> onRedraw;

  @override
  State<_DesktopEssay> createState() => _DesktopEssayState();
}

class _DesktopEssayState extends State<_DesktopEssay> {
  final text = TextEditingController();
  final focus = FocusNode();
  final undo = UndoHistoryController();
  final scroll = ScrollController();
  late Session session;
  late String profile;
  late EssayDraft draft;
  late String key;
  bool loading = true, busy = false, loadFailed = false;
  int revision = 0;
  String status = 'Salvando…';
  Timer? debounce, tick;
  Future<void> writes = Future.value();
  late final void Function() stopHide;
  AppLifecycleListener? lifecycle;
  double scale = 1;

  bool get solo => widget.room == null;
  DateTime? get end => solo ? draft.end : widget.essay.end;
  DateTime? get limit => widget.essay.limit;
  bool get ended => end != null && !session.now().isBefore(end!);
  bool get closed => !solo && limit != null && !session.now().isBefore(limit!);
  bool get locked => draft.delivered || closed;
  bool get frozen => locked || ended || busy;
  String get roomKey => widget.room?.id ?? 'solo';

  @override
  void initState() {
    super.initState();
    stopHide = listenEssayPageHide(flush);
    lifecycle = AppLifecycleListener(onHide: flush, onPause: flush);
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !loading) setState(() {});
    });
    focus.addListener(() {
      if (focus.hasFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && focus.hasFocus) disableEssaySpellcheck();
        });
        Future<void>.delayed(const Duration(milliseconds: 100), () {
          if (mounted && focus.hasFocus) disableEssaySpellcheck();
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loading || _started) return;
    _started = true;
    session = context.s;
    profile = widget.room?.profile ?? session.essayProfile();
    unawaited(restore());
  }

  bool _started = false;

  Future<void> restore() async {
    final essay = widget.essay;
    key = essayKey(profile, roomKey, essay.topic);
    final result = await session.registry.run('essay.read', key);
    if (!mounted) return;
    if (result is ActionFailure) {
      setState(() {
        loading = false;
        loadFailed = true;
      });
      return;
    }
    draft = EssayDraft(topic: essay.topic, minutes: solo ? 60 : essay.minutes)
      ..end = essay.end;
    if (result is ActionSuccess &&
        result.value is String &&
        (result.value as String).isNotEmpty) {
      try {
        draft = EssayDraft.decode(result.value as String);
      } on FormatException {
        setState(() {
          loading = false;
          loadFailed = true;
        });
        return;
      }
    }
    text.value = TextEditingValue(
      text: draft.text,
      selection: TextSelection.collapsed(offset: draft.text.length),
    );
    text.addListener(changed);
    setState(() {
      loading = false;
      loadFailed = false;
    });
    flush();
  }

  void changed() {
    if (draft.text == text.text) return;
    draft.text = text.text;
    schedule();
  }

  void schedule() {
    setState(() {
      status = 'Salvando…';
      revision++;
    });
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 250), flush);
  }

  void flush() {
    if (loading || loadFailed) return;
    debounce?.cancel();
    final savedRevision = ++revision;
    final savedKey = key;
    final value = draft.encode();
    final pointer = essayKey(profile, roomKey, null);
    final topic = draft.topic.toString();
    writes = writes.then((_) async {
      final result = await session.registry.run('essay.save', (
        key: savedKey,
        value: value,
      ));
      final active = solo && result is ActionSuccess
          ? await session.registry.run('essay.save', (
              key: pointer,
              value: topic,
            ))
          : result;
      if (mounted && key == savedKey && revision == savedRevision) {
        setState(
          () => status = active is ActionSuccess
              ? 'Salvo agora'
              : 'Falha ao salvar neste dispositivo',
        );
      }
    });
  }

  @override
  void dispose() {
    flush();
    text.removeListener(changed);
    text.dispose();
    focus.dispose();
    undo.dispose();
    scroll.dispose();
    tick?.cancel();
    debounce?.cancel();
    stopHide();
    lifecycle?.dispose();
    super.dispose();
  }

  void indent() {
    if (frozen) return;
    focus.requestFocus();
    final selection = text.selection;
    final start = selection.isValid ? selection.start : text.text.length;
    final finish = selection.isValid ? selection.end : start;
    text.value = TextEditingValue(
      text: text.text.replaceRange(start, finish, '    '),
      selection: TextSelection.collapsed(offset: start + 4),
    );
  }

  Future<void> attach() async {
    if (locked || busy) return;
    setState(() => busy = true);
    try {
      final selected = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Imagem ou PDF',
            extensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
            uniformTypeIdentifiers: [
              'public.jpeg',
              'public.png',
              'org.webmproject.webp',
              'com.adobe.pdf',
            ],
            mimeTypes: [
              'image/jpeg',
              'image/png',
              'image/webp',
              'application/pdf',
            ],
          ),
        ],
      );
      if (selected == null) return;
      final extension = selected.name.toLowerCase().split('.').last;
      if (!const {'jpg', 'jpeg', 'png', 'webp', 'pdf'}.contains(extension)) {
        if (mounted) {
          context.message('Escolha uma imagem JPG, PNG, WebP ou PDF.');
        }
        return;
      }
      final bytes = await selected.readAsBytes();
      if (!mounted || locked) return;
      setState(() {
        draft.filename = selected.name;
        draft.file = bytes;
      });
      flush();
    } on Exception {
      if (mounted) context.message('Não foi possível abrir o arquivo.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deliver() async {
    if (locked || busy) return;
    if (!await _confirm(
      context,
      'Entregar redação?',
      'O trabalho ficará disponível somente para leitura neste dispositivo.',
    )) {
      return;
    }
    if (!mounted || locked || busy) return;
    setState(() => draft.delivered = true);
    flush();
  }

  Future<void> redraw() async {
    if (!await _confirm(
      context,
      'Sortear outro tema?',
      'O texto, o arquivo e o tempo desta proposta serão descartados.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    debounce?.cancel();
    await writes;
    if (!mounted) return;
    final result = await session.registry.run('essay.save', (
      key: key,
      value: '',
    ));
    if (!mounted) return;
    if (result is ActionFailure) {
      setState(() => busy = false);
      context.message('Não foi possível descartar o rascunho.');
      return;
    }
    final next =
        (draft.topic +
            1 +
            session.random.nextInt(entries('TEMAS').length - 1)) %
        entries('TEMAS').length;
    text.removeListener(changed);
    setState(() {
      busy = false;
      draft = EssayDraft(topic: next, minutes: 60);
      key = essayKey(profile, roomKey, next);
      session.solo = Essay(next, 60);
      text.value = const TextEditingValue(
        selection: TextSelection.collapsed(offset: 0),
      );
    });
    text.addListener(changed);
    widget.onRedraw(session.solo!);
    flush();
  }

  Future<void> loadExample() async {
    final example = essayExampleFor(draft.topic);
    if (example == null || frozen) return;
    if (text.text.isNotEmpty &&
        !await _confirm(
          context,
          'Carregar exemplo?',
          'O exemplo substituirá o texto atual. Você poderá desfazer a alteração.',
        )) {
      return;
    }
    if (!mounted || frozen) return;
    focus.requestFocus();
    text.value = TextEditingValue(
      text: example,
      selection: const TextSelection.collapsed(offset: 0),
    );
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> copyPrompt() async {
    final topic = entries('TEMAS')[draft.topic];
    final command = topic['comando'] as String?;
    final prompt =
        '${draft.fileMode ? 'Transcreva a redação em anexo, indicando trechos ilegíveis. ' : ''}'
        'Analise tese, argumentação, coesão e norma-padrão. Cite três melhorias e não atribua nota oficial.\n\n'
        'Tema: ${topic['t']}\n\n${command == null ? '' : '$command\n\n'}${(topic['tx'] as List).map((t) => '${t['h']}\n${t['p']}').join('\n\n')}'
        '${draft.fileMode ? '' : '\n\nRedação:\n${draft.text}'}';
    await Clipboard.setData(ClipboardData(text: prompt));
    if (mounted) context.message('Prompt copiado.');
  }

  TextStyle get paperStyle =>
      (context.tt.bodyMedium ?? const TextStyle()).copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 30 / 16,
        color: context.colors.onSurface,
      );

  int countLines() {
    if (text.text.isEmpty) return 0;
    final painter = TextPainter(
      text: TextSpan(text: text.text, style: paperStyle),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      strutStyle: StrutStyle(
        fontFamily: paperStyle.fontFamily,
        fontSize: 16,
        height: 30 / 16,
        forceStrutHeight: true,
      ),
    )..layout(maxWidth: 480);
    final count = painter.computeLineMetrics().length;
    painter.dispose();
    return count;
  }

  Widget paper(int count) {
    final colors = context.colors;
    final rows = max(30, count);
    final height = rows * 30.0 + 44;
    return SingleChildScrollView(
      controller: scroll,
      child: Center(
        child: SizedBox(
          width: 544 * scale,
          height: height * scale,
          child: FittedBox(
            fit: BoxFit.fill,
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 544,
              height: height,
              child: ColoredBox(
                color: colors.surface,
                child: Stack(
                  children: [
                    Positioned(
                      left: 38,
                      top: 0,
                      bottom: 0,
                      child: ColoredBox(
                        color: colors.outlineVariant,
                        child: const SizedBox(width: 1),
                      ),
                    ),
                    Positioned(
                      top: 20,
                      left: 0,
                      width: 36,
                      child: Column(
                        children: [
                          for (var i = 1; i <= rows; i++)
                            Container(
                              height: 30,
                              width: 36,
                              decoration: BoxDecoration(
                                color: i >= 20 && i <= 30
                                    ? colors.primaryContainer
                                    : null,
                                border: i > 30
                                    ? Border(
                                        left: BorderSide(
                                          color: colors.error,
                                          width: 3,
                                        ),
                                      )
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$i',
                                style: paperStyle.copyWith(
                                  fontSize: 13,
                                  height: 1,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 20,
                      left: 48,
                      width: 480,
                      child: Column(
                        children: [
                          for (var i = 0; i < rows; i++)
                            Container(
                              height: 30,
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 48,
                      top: 20,
                      width: 480,
                      height: rows * 30.0,
                      child: Focus(
                        onKeyEvent: (_, event) {
                          if (event is KeyDownEvent &&
                              event.logicalKey == LogicalKeyboardKey.tab &&
                              !HardwareKeyboard.instance.isShiftPressed &&
                              !frozen) {
                            indent();
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: MediaQuery.withNoTextScaling(
                          child: TextField(
                            controller: text,
                            focusNode: focus,
                            undoController: undo,
                            readOnly: frozen,
                            inputFormatters: [
                              TextInputFormatter.withFunction(
                                (oldValue, newValue) =>
                                    frozen ? oldValue : newValue,
                              ),
                            ],
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            style: paperStyle,
                            strutStyle: StrutStyle(
                              fontFamily: paperStyle.fontFamily,
                              fontSize: 16,
                              height: 30 / 16,
                              forceStrutHeight: true,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              isCollapsed: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            autocorrect: false,
                            enableSuggestions: false,
                            spellCheckConfiguration:
                                const SpellCheckConfiguration.disabled(),
                            textCapitalization: TextCapitalization.none,
                            smartDashesType: SmartDashesType.disabled,
                            smartQuotesType: SmartQuotesType.disabled,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget filePreview() {
    final file = draft.file;
    if (file == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: locked || busy ? null : attach,
          icon: const Icon(Icons.upload_file),
          label: const Text('Escolher arquivo · JPG, PNG, WebP ou PDF'),
        ),
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                draft.filename ?? '',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!locked) ...[
              TextButton(
                onPressed: busy ? null : attach,
                child: const Text('Trocar'),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(() {
                          draft.file = null;
                          draft.filename = null;
                        });
                        flush();
                      },
                child: const Text('Remover'),
              ),
            ],
          ],
        ),
        Expanded(
          child: draft.filename!.toLowerCase().endsWith('.pdf')
              ? PdfViewer.data(
                  file,
                  sourceName: draft.filename!,
                  params: PdfViewerParams(
                    sizeDelegateProvider: PdfViewerSizeDelegateProviderLegacy(
                      calculateInitialZoom: (_, _, fitWidth, _) => fitWidth,
                    ),
                    errorBannerBuilder: (_, _, _, _) => const Center(
                      child: Text('Não foi possível exibir o PDF.'),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Image.memory(
                    file,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Text('Não foi possível exibir a imagem.'),
                  ),
                ),
        ),
      ],
    );
  }

  void zoom(int step, double maximum) {
    final position = scroll.hasClients ? scroll.offset / scale : 0.0;
    setState(() {
      draft.zoom += step;
    });
    final next = zoomScale(maximum);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        scroll.jumpTo(
          (position * next).clamp(0.0, scroll.position.maxScrollExtent),
        );
      }
    });
    schedule();
  }

  double zoomScale(double maximum) => [
    min(.875, maximum - .18),
    min(1.0, maximum - .12),
    min(1.125, maximum - .06),
    maximum,
  ][draft.zoom];

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (loadFailed) {
      return Scaffold(
        body: DesktopPage(
          title: solo ? 'Redação individual' : 'Redação em sala',
          actions: _standaloneBack(context),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Não foi possível ler o rascunho neste dispositivo.',
                ),
                TextButton(
                  onPressed: () {
                    setState(() => loading = true);
                    unawaited(restore());
                  },
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final c = context;
    final topic = entries('TEMAS')[draft.topic];
    final lines = countLines();
    final title = solo ? 'Redação individual' : 'Redação em sala';
    final remaining = end == null
        ? draft.minutes * 60
        : max(0, (end!.difference(session.now()).inMilliseconds / 1000).ceil());
    final canDeliver = draft.fileMode
        ? draft.file != null
        : draft.text.isNotEmpty;
    return Scaffold(
      body: DesktopPage(
        title: title,
        actions: _standaloneBack(c),
        body: LayoutBuilder(
          builder: (c, constraints) {
            final width = constraints.maxWidth;
            final maximum = min(1.25, max(.62, (width - 324) / 544));
            scale = zoomScale(maximum);
            final right = min(width - 284, max(width * .585, scale * 544 + 44));
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: AppPanel(
                    radius: 24,
                    margin: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        c.hint(
                          draft.delivered
                              ? 'Entrega privada'
                              : 'Tempo de escrita',
                        ),
                        c.heading(
                          draft.delivered
                              ? 'Entregue'
                              : closed
                              ? 'Prazo encerrado'
                              : ended
                              ? 'Tempo esgotado'
                              : _clock(remaining),
                        ),
                        if (!solo && limit != null)
                          c.hint(
                            'Entrega até ${MaterialLocalizations.of(c).formatFullDate(limit!)} · ${TimeOfDay.fromDateTime(limit!).format(c)}',
                          ),
                        if (solo && end == null && !locked)
                          c.action('Iniciar tempo', () {
                            setState(
                              () => draft.end = session.now().add(
                                Duration(minutes: draft.minutes),
                              ),
                            );
                            flush();
                          }),
                        Expanded(
                          child: ListView(
                            children: [
                              c.hint(solo ? 'Tema sorteado' : 'Tema da turma'),
                              c.heading(topic['t']),
                              if (topic['prova'] case final String exam)
                                c.hint('Tema real · ${topic['banca']} · $exam'),
                              const Text(
                                'Produza um texto dissertativo-argumentativo de 20 a 30 linhas.',
                              ),
                              if (topic['comando'] case final String command)
                                Text(command),
                              for (final item in topic['tx'] as List) ...[
                                c.label(item['h']),
                                Text(item['p']),
                              ],
                            ],
                          ),
                        ),
                        c.action(
                          'Copiar prompt de correção',
                          copyPrompt,
                          soft: true,
                          icon: Icons.copy,
                        ),
                        if (solo)
                          TextButton(
                            onPressed: busy ? null : redraw,
                            child: const Text('Sortear outro tema'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: right,
                  child: AppPanel(
                    radius: 24,
                    margin: EdgeInsets.zero,
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          runSpacing: 4,
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: false,
                                  label: Text('Digitar'),
                                  icon: Icon(Icons.edit),
                                ),
                                ButtonSegment(
                                  value: true,
                                  label: Text('Enviar arquivo'),
                                  icon: Icon(Icons.upload_file),
                                ),
                              ],
                              selected: {draft.fileMode},
                              onSelectionChanged: locked || busy
                                  ? null
                                  : (value) {
                                      setState(
                                        () => draft.fileMode = value.single,
                                      );
                                      flush();
                                    },
                            ),
                            FilledButton(
                              onPressed: locked || busy || !canDeliver
                                  ? null
                                  : deliver,
                              child: Text(
                                draft.delivered
                                    ? 'Entregue'
                                    : solo
                                    ? 'Entregar redação'
                                    : 'Guardar para a sala',
                              ),
                            ),
                          ],
                        ),
                        if (!draft.fileMode) ...[
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IconButton(
                                tooltip: 'Desfazer',
                                onPressed: frozen ? null : undo.undo,
                                icon: const Icon(Icons.undo),
                              ),
                              IconButton(
                                tooltip: 'Refazer',
                                onPressed: frozen ? null : undo.redo,
                                icon: const Icon(Icons.redo),
                              ),
                              IconButton(
                                tooltip: 'Recuar parágrafo · Tab',
                                onPressed: frozen ? null : indent,
                                icon: const Icon(Icons.format_indent_increase),
                              ),
                              IconButton(
                                tooltip: 'Diminuir letra',
                                onPressed: draft.zoom == 0
                                    ? null
                                    : () => zoom(-1, maximum),
                                icon: const Text('A−'),
                              ),
                              IconButton(
                                tooltip: 'Aumentar letra',
                                onPressed: draft.zoom == 3
                                    ? null
                                    : () => zoom(1, maximum),
                                icon: const Text('A+'),
                              ),
                              IconButton(
                                tooltip: 'Copiar texto',
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: text.text),
                                  );
                                  if (context.mounted) {
                                    context.message('Texto copiado.');
                                  }
                                },
                                icon: const Icon(Icons.copy),
                              ),
                              IconButton(
                                tooltip: 'Carregar exemplo de redação',
                                onPressed:
                                    frozen ||
                                        essayExampleFor(draft.topic) == null
                                    ? null
                                    : loadExample,
                                icon: const Icon(Icons.description_outlined),
                              ),
                              Text(
                                lines > 30
                                    ? '$lines linhas · Acima de 30'
                                    : '$lines de 30 linhas',
                                style: TextStyle(
                                  color: lines > 30
                                      ? c.colors.error
                                      : lines >= 20
                                      ? c.colors.primary
                                      : null,
                                ),
                              ),
                            ],
                          ),
                          Expanded(child: paper(lines)),
                        ] else
                          Expanded(child: filePreview()),
                        const Divider(),
                        Text(
                          'Somente neste dispositivo · ${draft.delivered && !status.startsWith('Falha') ? 'Entregue · Só leitura' : status}',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
