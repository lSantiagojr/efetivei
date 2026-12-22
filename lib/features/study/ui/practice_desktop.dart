part of 'screens.dart';

class _PracticeDesktop extends StatefulWidget {
  const _PracticeDesktop();
  @override
  State<_PracticeDesktop> createState() => _PracticeDesktopState();
}

class _PracticeDesktopState extends State<_PracticeDesktop> {
  PracticeSnapshot? _bank;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final result = await context.s.registry.run('practice.open', true);
    if (mounted && result is ActionSuccess<PracticeSnapshot>) {
      setState(() => _bank = result.value);
    }
  }

  Future<void> _train({bool timed = false}) async {
    final ids = await _bankSubjects(context);
    if (!mounted) return;
    await context.push(
      BankPracticeScreen(
        subjects: ids,
        pickFirst: true,
        quick: true,
        timed: timed,
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openTool(int index, {bool pick = false}) async {
    await _tool(context, index, pick: pick);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext c) {
    final tools = entries('TOOLS');
    final look = RitmoTokens.of(c);
    final first = _bank?.attempts.isEmpty == true;
    final noFavorites = _bank?.questions.every((q) => !q.bookmarked) == true;
    final spacing = MediaQuery.sizeOf(c).width >= 1600 ? 16.0 : 10.0;
    final groups = [
      ('Quero praticar', [0, 3, 6]),
      ('Quero me testar', [1, 4]),
      ('Quero revisar', [5, 7, 2]),
    ];
    return DesktopPage(
      title: 'Praticar',
      body: ListView(
        children: [
          RiseIn(
            distance: 12,
            child: AppPanel(
              color: look.highlight,
              radius: RitmoTokens.highlightRadius,
              padding: const EdgeInsets.all(20),
              margin: EdgeInsets.only(bottom: spacing),
              onTap: first ? () => _train() : () => _openTool(0, pick: true),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          first
                              ? 'Seu primeiro treino'
                              : 'Escolher o que estudar',
                          style: c.tt.titleLarge?.copyWith(
                            color: look.onHighlight,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          first
                              ? 'Escolha uma matéria e experimente cinco questões.'
                              : 'Matérias, assuntos e quantidade',
                          style: c.tt.bodyMedium?.copyWith(
                            color: look.onHighlight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward, color: look.onHighlight),
                ],
              ),
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, group) in groups.indexed) ...[
                  if (index != 0) SizedBox(width: spacing),
                  Expanded(
                    child: RiseIn(
                      distance: 12,
                      order: index,
                      child: AppPanel(
                        padding: EdgeInsets.all(spacing),
                        margin: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(group.$1, style: c.tt.titleMedium),
                            SizedBox(height: spacing),
                            for (final (position, i) in group.$2.indexed) ...[
                              if (position != 0) SizedBox(height: spacing),
                              Expanded(
                                child: _PracticeDesktopTile(
                                  icon: _icons[i],
                                  tone: i,
                                  title: tools[i]['n'],
                                  subtitle: i == 5 && first
                                      ? 'Erros das suas próximas rodadas'
                                      : i == 7 && noFavorites
                                      ? 'Marque questões durante o treino'
                                      : tools[i]['d'],
                                  onTap: () => _openTool(i),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: spacing),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _PracticeDesktopTile(
                    icon: Icons.history,
                    tone: 4,
                    title: 'Histórico de respostas',
                    subtitle: first
                        ? 'Suas tentativas ficam aqui'
                        : 'Consultar tentativas no banco',
                    onTap: () =>
                        c.push(const BankPracticeScreen(historyOnly: true)),
                  ),
                ),
                SizedBox(width: spacing),
                const Expanded(
                  child: _PracticeDesktopTile(
                    icon: Icons.content_paste_outlined,
                    tone: 0,
                    title: 'Trazer do assistente',
                    subtitle: 'Importação de flashcards e questões ainda indisponível',
                    onTap: null,
                  ),
                ),
              ],
            ),
          ),
          if (MediaQuery.sizeOf(c).height >= 900) ...[
            SizedBox(height: spacing),
            AppPanel(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Tem dez minutos?', style: c.tt.titleMedium),
                        c.hint('Uma rodada de cinco questões com tempo total.'),
                      ],
                    ),
                  ),
                  gapX,
                  ActionButton(
                    onPressed: () => _train(timed: true),
                    icon: const Icon(Icons.schedule),
                    child: const Text('Treino rápido'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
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
  final VoidCallback? onTap;

  @override
  State<_PracticeDesktopTile> createState() => _PracticeDesktopTileState();
}

class _PracticeDesktopTileState extends State<_PracticeDesktopTile> {
  bool hovered = false;

  @override
  Widget build(BuildContext c) {
    final duration = Motion.of(c, Motion.fast);
    return MouseRegion(
      onEnter: widget.onTap == null
          ? null
          : (_) => setState(() => hovered = true),
      onExit: widget.onTap == null
          ? null
          : (_) => setState(() => hovered = false),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.sizeOf(c).height >= 900 ? 100 : 88,
        ),
        child: AppPanel(
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.all(12),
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
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: c.tt.titleSmall),
                    c.hint(widget.subtitle),
                  ],
                ),
              ),
              if (widget.onTap != null)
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
      ),
    );
  }
}
