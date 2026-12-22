part of 'screens.dart';

Widget _avatar(Uint8List? image, [double size = 40]) => ClipOval(
  child: SizedBox.square(
    dimension: size,
    child: image == null
        ? SvgPicture.asset('assets/avatar.svg')
        : Image.memory(image, fit: BoxFit.cover),
  ),
);

class _Home extends StatefulWidget {
  const _Home();
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  PracticeSnapshot? bank;
  int _request = 0;
  DateTime? day;
  int visit = 0;
  bool active = false, expanded = false, opening = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final today = planDay(context.s.now());
    if (visible && (!active || day != today)) {
      final session = context.s;
      final stamp = today.toIso8601String();
      final resume = session.text('companionDay') == stamp
          ? session.count('companionVisit')
          : 0;
      visit = day == today ? visit + 1 : resume;
      if (session.registry.names.contains('study.select')) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !active || day != today) return;
          session.update({'companionDay': stamp, 'companionVisit': visit + 1});
        });
      }
      day = today;
      _refresh();
    }
    active = visible;
  }

  Future<void> _refresh() async {
    final request = ++_request;
    final result = await _readPracticeBank(context);
    if (!mounted || request != _request) return;
    setState(() => bank = result);
  }

  Future<void> _train({
    bool timed = false,
    bool pick = false,
    Companion? focus,
  }) async {
    List<String> ids;
    try {
      ids = await _bankSubjects(context);
    } on Exception {
      ids = const [];
      if (mounted) {
        context.message(
          'Não consegui filtrar pelo objetivo. Escolha entre todas as matérias.',
        );
      }
    }
    if (!mounted) return;
    await context.push(
      BankPracticeScreen(
        subjects: ids,
        quick: !pick,
        timed: timed,
        pickFirst: pick,
        initialSubject: focus?.subject,
        initialTopic: focus?.topic,
      ),
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s, now = s.now();
    final dayStudy = orderDayStudy(s.planner.onDay(planDay(now)), bank);
    final next = _nextBlock(c, dayStudy.blocks);
    final review = next?.activity == StudyActivity.review ? next : null;
    final newActivity = review == null ? next : null;
    final snapshot = bank;
    final history = snapshot == null
        ? null
        : [
            for (final a in snapshot.attempts)
              (
                date: DateTime.fromMillisecondsSinceEpoch(a.answeredMillis),
                subject: snapshot.byId[a.questionId]?.subjectKey ?? '',
                topic: snapshot.byId[a.questionId]?.topic ?? '',
                right: a.selected == a.expected,
              ),
          ];
    final reviewTitle = review == null
        ? null
        : review.subjectKey == wholeExamKey
        ? _blockTitle(c, review)
        : [
            GoalScope.of(c).subjectName(review.subjectKey),
            ?review.topic,
          ].join(' · ');
    final voice = Companion.choose(
      now: now.toLocal(),
      name: s.hasOwnName ? s.name : null,
      exam: GoalScope.of(c).goal?.examDate,
      activity: s.recentActivity.map((a) => a.startedAt.toLocal()),
      attempts: history,
      nextActivity: newActivity == null ? null : _blockTitle(c, newActivity),
      review: review == null
          ? null
          : (
              title: reviewTitle!,
              subject: review.subjectKey == wholeExamKey
                  ? null
                  : blockPracticeSubject(review),
              topic: review.topic,
              reason: review.reason,
            ),
      visit: visit,
    );
    final desktop = isDesktop(c);
    final firstRound =
        desktop &&
        bank?.attempts.isEmpty == true &&
        s.planner.latest == null &&
        !s.planner.loading &&
        !s.planner.failed &&
        GoalScope.of(c).goal == null &&
        s.minutesToday == 0 &&
        s.recentActivity.isEmpty &&
        s.count('cards') == 0 &&
        s.studyTotals.isEmpty;
    final completed = _completedMinutes(c, dayStudy.blocks);
    final screenSize = MediaQuery.sizeOf(c);
    final desktopCoverHeight = screenSize.height >= 900
        ? (screenSize.width >= wideDesktopBreakpoint ? 208.0 : 164.0)
        : (screenSize.width >= wideDesktopBreakpoint ? 164.0 : 142.0);
    final artStyle = c.tt.headlineSmall?.copyWith(color: Illustration.white);
    Widget option(
      IconData icon,
      String title,
      String details,
      VoidCallback tap, {
      int tone = 0,
    }) => desktop
        ? _HomeShortcut(
            icon: icon,
            title: title,
            details: details,
            onTap: tap,
            tone: tone,
          )
        : Semantics(
            button: true,
            child: PressFeedback(
              onPressed: tap,
              builder: (press) => c.line(icon, title, details, tap: press),
            ),
          );
    final alternatives = <Widget>[
      option(
        Icons.timer_outlined,
        'Tenho 10 minutos',
        'Até cinco questões com tempo total',
        () => _train(timed: true),
      ),
      option(
        Icons.tune,
        'Quero escolher a matéria',
        'Escolha também os assuntos',
        () => _train(pick: true),
        tone: 1,
      ),
      option(
        Icons.assignment_outlined,
        'Quero me testar',
        'Simulado com tempo total',
        () => _openMock(c),
        tone: 2,
      ),
      option(
        Icons.people_outline,
        'Estudar com a turma',
        'Entre em uma sala ou crie a sua',
        () => GoRouter.of(c).go('/salas'),
        tone: 3,
      ),
    ];
    final greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          firstRound && !s.hasOwnName ? 'Boas-vindas!' : voice.greeting,
          style: artStyle,
        ),
        if (voice.context.isNotEmpty ||
            firstRound ||
            (desktop && completed > 0))
          Text(
            desktop && completed > 0
                ? 'Você já estudou $completed minutos hoje.'
                : firstRound
                ? 'Uma rodada curta para conhecer o treino.'
                : voice.context,
            style: c.tt.bodyMedium?.copyWith(
              color: Illustration.white,
              shadows: [
                Shadow(
                  color: c.colors.scrim.withValues(alpha: .6),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
      ],
    );
    final cover = c.panel(
      [
        Stack(
          children: [
            Positioned.fill(
              child: SvgPicture.asset(
                'assets/ritmo.svg',
                fit: BoxFit.cover,
                alignment: Alignment.bottomRight,
              ),
            ),
            Container(
              width: double.infinity,
              constraints: BoxConstraints(
                minHeight: desktop ? desktopCoverHeight : 164,
              ),
              padding: desktop
                  ? const EdgeInsets.all(20)
                  : const EdgeInsets.fromLTRB(18, 16, 36, 44),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    desktop
                        ? RitmoTokens.of(c).highlight
                        : c.colors.scrim.withValues(alpha: .38),
                    c.colors.scrim.withValues(alpha: 0),
                  ],
                  stops: desktop ? const [0, .72] : const [0, .62],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: desktop
                  ? Align(
                      alignment: Alignment.topLeft,
                      child: FractionallySizedBox(
                        widthFactor: .65,
                        alignment: Alignment.topLeft,
                        child: greeting,
                      ),
                    )
                  : greeting,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (desktop && next != null) ...[
                c.hint('Próximo bloco · ${_span(next.minutes)}'),
                gap,
              ],
              Text(
                firstRound
                    ? 'Vamos começar com cinco questões?'
                    : voice.message,
                style: c.tt.titleMedium,
              ),
              if (firstRound)
                c.hint(
                  'Responda no seu ritmo e confira a explicação depois de cada resposta.',
                ),
              gap,
              c.action(
                firstRound
                    ? 'Começar treino'
                    : voice.action == NextStudy.review
                    ? 'Abrir revisão'
                    : desktop && next != null
                    ? 'Iniciar atividade'
                    : 'Começar por aqui',
                opening
                    ? null
                    : () async {
                        setState(() => opening = true);
                        try {
                          if (firstRound) {
                            await _train();
                          } else if ((voice.action == NextStudy.review ||
                                  voice.action == NextStudy.planned) &&
                              next != null) {
                            await _startNextBlock(c, next);
                            if (mounted) await _refresh();
                          } else {
                            await _train(
                              focus: voice,
                              pick: voice.action == NextStudy.choose,
                            );
                          }
                        } finally {
                          if (mounted) setState(() => opening = false);
                        }
                      },
              ),
              if (desktop)
                TextButton(
                  onPressed: firstRound
                      ? () => GoRouter.of(c).go('/praticar')
                      : () => _train(pick: true),
                  child: Text(
                    firstRound
                        ? 'Ver outros formatos'
                        : 'Escolher outra matéria',
                  ),
                ),
              if (!desktop)
                Semantics(
                  expanded: expanded,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => setState(() => expanded = !expanded),
                    child: const Text(
                      'Hoje quero outra coisa',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              if (!desktop && expanded)
                for (final (index, alternative) in alternatives.indexed) ...[
                  if (index != 0) rule,
                  alternative,
                ],
            ],
          ),
        ),
      ],
      padding: EdgeInsets.zero,
      radius: RitmoTokens.heroRadius,
    );
    final agenda = c.panel([
      _TodayPlan(dayStudy, next: next, onReturn: _refresh),
    ]);
    if (desktop) {
      return c.list([
        const SizedBox(height: 8),
        Text('Hoje', style: c.tt.headlineMedium),
        c.hint(
          '${weekdays[now.weekday - 1]}, ${now.day} de ${months[now.month - 1]}',
        ),
        const SizedBox(height: 24),
        _StudyDesktopSplit(
          equalHeight: true,
          screenHeight: false,
          leading: RiseIn(distance: 12, child: cover),
          trailing: RiseIn(
            distance: 12,
            child: c.panel([
              Expanded(
                child: _TodayPlan(dayStudy, next: next, onReturn: _refresh),
              ),
            ]),
          ),
        ),
        c.label('Hoje quero outra coisa'),
        _StudyDesktopSplit(
          equalHeight: true,
          screenHeight: false,
          leading: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var start = 0; start < alternatives.length; start += 2)
                Padding(
                  padding: EdgeInsets.only(top: start == 0 ? 0 : 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (index, tile)
                          in alternatives.skip(start).take(2).indexed) ...[
                        if (index != 0) const SizedBox(width: 10),
                        Expanded(child: tile),
                      ],
                      if (start + 1 == alternatives.length) ...[
                        const SizedBox(width: 10),
                        const Spacer(),
                      ],
                    ],
                  ),
                ),
            ],
          ),
          trailing: const _GoalCard(fill: true),
        ),
      ]);
    }
    return c.list([
      if (!isDesktop(c))
        Row(
          children: [
            IconButton(
              tooltip: 'Abrir menu',
              onPressed: Scaffold.of(c).openDrawer,
              icon: const Icon(Icons.menu),
            ),
            Expanded(
              child: InkWell(
                onTap: () => _profile(c),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: RitmoTokens.minimumTapSize,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hoje',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: c.tt.titleMedium,
                      ),
                      c.hint(
                        '${weekdays[now.weekday - 1]}, ${now.day} de ${months[now.month - 1]}',
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Abrir perfil',
              onPressed: () => _profile(c),
              padding: const EdgeInsets.all(4),
              icon: _avatar(s.avatar),
            ),
          ],
        ),
      if (!isDesktop(c)) gap,
      cover,
      agenda,
      const _GoalCard(),
    ]);
  }
}

/// Cartão do objetivo na Home: contagem até a prova ou convite para definir.
class _GoalCard extends StatelessWidget {
  const _GoalCard({this.fill = false});
  final bool fill;
  @override
  Widget build(BuildContext context) {
    final c = context, goal = GoalScope.of(c).goal;
    if (goal == null) {
      final intro = [
        Text('Seu objetivo', style: c.tt.titleLarge),
        c.hint(
          'Estude para um concurso específico ou escolha as matérias que interessam.',
        ),
      ];
      return c.panel(
        [
          if (fill && isDesktop(c)) const Spacer(),
          if (isDesktop(c)) ...intro,
          if (fill && isDesktop(c)) const SizedBox(height: 8),
          c.line(
            Icons.flag_outlined,
            'Definir meu objetivo',
            'Concurso, banca e matérias para montar seu plano.',
          ),
          if (fill && isDesktop(c)) const Spacer(),
        ],
        tap: () => openGoalForm(c),
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: fill ? 16 : 6),
      );
    }
    final exam = goal.examDate;
    final days = exam == null
        ? null
        : DateUtils.dateOnly(exam)
              .difference(DateUtils.dateOnly(c.s.now()))
              .inDays;
    final tone = c.tone(
      days == null || days > 30
          ? 0
          : days <= 7
          ? 5
          : 1,
    );
    final panel = days != null && days <= 7
        ? Illustration.tint(c.colors, tone)
        : c.colors.surfaceContainerLow;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(goal.title, style: c.tt.titleSmall),
        c.hint(
          goal.source == GoalOrigin.general
              ? 'Só estudando'
              : exam != null
              ? 'Prova · ${_date(exam)}/${exam.year} · ${goal.boardLabel}'
              : goal.noNotice
              ? 'Ainda sem edital · ${goal.boardLabel}'
              : 'Data da prova a definir · ${goal.boardLabel}',
          color: Illustration.readableText(c.colors.onSurfaceVariant, panel),
        ),
      ],
    );
    final label = days == null
        ? null
        : days < 0
        ? 'Encerrada'
        : days == 0
        ? 'Hoje'
        : days == 1
        ? 'Amanhã'
        : '$days dias';
    final overlay = tone.withValues(alpha: .12);
    final badge = label == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: overlay,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              style: c.tt.titleSmall?.copyWith(
                color: Illustration.readableText(tone, panel, overlay: overlay),
              ),
            ),
          );
    return c.panel(tap: () => openGoalForm(c), [
      Row(
        children: [
          IconBadge(Icons.flag_outlined, color: tone),
          gapX,
          Expanded(
            child: isDesktop(c)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      details,
                      if (badge != null) ...[gap, badge],
                    ],
                  )
                : LayoutBuilder(
                    builder: (context, box) {
                      if (badge == null) return details;
                      final remaining =
                          box.maxWidth -
                          textWidth(context, label!, c.tt.titleSmall) -
                          24;
                      if (remaining <
                          MediaQuery.textScalerOf(context).scale(15) * 5) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [details, gap, badge],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: details),
                          badge,
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    ], color: panel);
  }
}

class _HomeShortcut extends StatefulWidget {
  const _HomeShortcut({
    required this.icon,
    required this.title,
    required this.details,
    required this.onTap,
    required this.tone,
  });

  final IconData icon;
  final String title, details;
  final VoidCallback onTap;
  final int tone;

  @override
  State<_HomeShortcut> createState() => _HomeShortcutState();
}

class _HomeShortcutState extends State<_HomeShortcut> {
  bool hovered = false;

  @override
  Widget build(BuildContext c) {
    final duration = Motion.of(c);
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: Semantics(
        button: true,
        child: AppPanel(
          onTap: widget.onTap,
          child: Row(
            children: [
              AnimatedRotation(
                turns: hovered ? -4 / 360 : 0,
                duration: duration,
                curve: Motion.curve,
                child: IconBadge(widget.icon, color: c.tone(widget.tone)),
              ),
              gapX,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: c.tt.titleSmall),
                    c.hint(widget.details),
                  ],
                ),
              ),
              AnimatedSlide(
                offset: Offset(hovered ? .15 : 0, 0),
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
