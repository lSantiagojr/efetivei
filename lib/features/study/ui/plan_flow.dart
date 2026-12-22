part of 'screens.dart';

String _kind(StudyActivity a) => switch (a) {
  StudyActivity.questions => 'Questões',
  StudyActivity.theory => 'Leitura',
  StudyActivity.review => 'Revisão',
  StudyActivity.flashcards => 'Flashcards',
  StudyActivity.mockExam => 'Simulado',
  StudyActivity.essay => 'Redação',
  StudyActivity.freeStudy => 'Estudo livre',
  StudyActivity.rubric => 'Grade da redação',
  StudyActivity.grading => 'Correção da redação',
  StudyActivity.rewrite => 'Reescrita',
  StudyActivity.strategy => 'Estratégia de prova',
};

String _blockTitle(BuildContext c, StudyCalendarBlock b) {
  if (b.subjectKey == wholeExamKey) {
    return switch (b.activity) {
      StudyActivity.review => switch (b.topic) {
        mockRetryTopic => 'Erros e chutes do simulado',
        notebookTopic => 'Caderno de erros',
        wildcardTopic => 'Reforço',
        _ => 'Correção do simulado',
      },
      StudyActivity.mockExam => 'Simulado · prova toda',
      _ => _kind(b.activity),
    };
  }
  final subject = GoalScope.of(c).subjectName(b.subjectKey);
  return b.activity == StudyActivity.essay
      ? 'Redação'
      : '${_kind(b.activity)} · $subject';
}

/// Até uma hora em minutos; daí em diante, horas e minutos.
String _span(int minutes) => minutes < 60
    ? '$minutes min'
    : minutes % 60 == 0
    ? '${minutes ~/ 60} h'
    : '${minutes ~/ 60} h ${minutes % 60} min';

String _details(StudyCalendarBlock b) => [
  ?b.topic,
  if (trailSessions(b).isEmpty)
    _span(b.minutes)
  else
    '${trailSessions(b).length} sessões de até 50 min',
  if (b.state == CalendarBlockState.fixed) 'Fixado',
  if (b.state == CalendarBlockState.completed) 'Concluído',
].join(' · ');

/// Detalhes e, na linha de baixo, por que o bloco entrou no plano.
String _summary(StudyCalendarBlock b) => [_details(b), ?b.reason].join('\n');

String? _script(StudyActivity a) => switch (a) {
  StudyActivity.theory => 'Roteiro: teoria curta, questões e correção.',
  StudyActivity.questions => 'Roteiro: questões, correção e teoria nos erros.',
  _ => null,
};

const _nothingToReview =
    'Ainda não há o que revisar. Comece pelas questões de hoje.';

Future<PracticeSnapshot?> _readPracticeBank(BuildContext c) async {
  final result = await c.s.registry.run('practice.open', true);
  return switch (result) {
    ActionSuccess(:final PracticeSnapshot value) => value,
    _ => null,
  };
}

StudyCalendarBlock? _nextBlock(
  BuildContext c,
  List<StudyCalendarBlock> items,
) => items.where((block) {
  final sessions = trailSessions(block);
  return block.state != CalendarBlockState.completed &&
      (sessions.isEmpty || _finishedSessions(c, block) < sessions.length);
}).firstOrNull;

Future<void> _startNextBlock(BuildContext c, StudyCalendarBlock block) async {
  final durations = trailSessions(block);
  if (durations.isEmpty) {
    await _startBlock(c, block);
  } else {
    final index = _finishedSessions(c, block);
    if (index < durations.length) {
      await _startTrailSession(c, block, index, durations);
    }
  }
}

int _completedMinutes(BuildContext c, List<StudyCalendarBlock> items) =>
    items.fold<int>(
      0,
      (n, b) =>
          n +
          (b.state == CalendarBlockState.completed
              ? b.minutes
              : trailSessions(b)
                    .take(_finishedSessions(c, b))
                    .fold(0, (sum, min) => sum + min)),
    );

class _TodayPlan extends StatelessWidget {
  const _TodayPlan(this.dayStudy, {required this.next, required this.onReturn});
  final DayStudy dayStudy;
  final StudyCalendarBlock? next;
  final Future<void> Function() onReturn;

  @override
  Widget build(BuildContext c) {
    final planner = c.s.planner;
    if (planner.loading) return const LinearProgressIndicator();
    final today = planDay(c.s.now());
    final items = dayStudy.blocks;
    final plan = planner.latest;
    final availability = plan != null && covers(plan, today)
        ? plan.routine.profile.dailyMinutes[today.weekday - 1]
        : 0;
    final next = this.next;
    final total = items.fold<int>(0, (n, b) => n + b.minutes);
    final done = _completedMinutes(c, items);
    final active = planner.hasWindow(today);
    final showAvailability = availability >= highDailyAvailabilityMinutes;
    final summary = [
      if (showAvailability) '${_span(availability)} disponíveis',
      if (total > 0) '${_span(done)} de ${_span(total)} concluídos',
    ].join(' · ');
    final desktop = isDesktop(c);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Seu dia', style: c.tt.titleLarge)),
            TextButton(
              onPressed: () => GoRouter.of(c).go('/plano'),
              child: const Text('Ver plano'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _HomeWeek(today: today),
        gap,
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!active || planner.failed) ...[
          Text(
            planner.latest == null
                ? 'Seu plano começa aqui'
                : 'Planeje os próximos dias',
            style: c.tt.titleLarge,
          ),
          gap,
          if (planner.failed)
            const Text('Não consegui abrir seu plano. Vamos tentar de novo?'),
          if (isDesktop(c) && plan == null && !planner.failed) ...[
            c.hint('Escolha os dias de estudo e quanto tempo tem em cada um.'),
            gap,
            c.action(
              'Montar minha semana',
              () => GoRouter.of(c).go('/plano'),
              icon: Icons.calendar_month_outlined,
            ),
          ] else
            const _PlanControl(),
        ] else ...[
          c.hint(
            next != null
                ? 'Próximo bloco'
                : total == 0
                ? 'Sem blocos hoje'
                : 'Dia concluído',
          ),
          if (next != null && trailSessions(next).isEmpty) ...[
            const SizedBox(height: 2),
            Text(_blockTitle(c, next), style: c.tt.titleLarge),
            const SizedBox(height: 4),
            c.hint(_summary(next)),
            gap,
            c.action('Iniciar atividade', () async {
              await _startBlock(c, next);
              if (c.mounted) await onReturn();
            }, icon: Icons.play_arrow),
          ],
          if (dayStudy.missingReview) ...[gap, c.hint(_nothingToReview)],
          if (summary.isNotEmpty) ...[gap, c.hint(summary)],
          if (isDesktop(c) && items.isNotEmpty)
            c.hint(
              '${items.where((b) => b.state == CalendarBlockState.completed).length} de ${items.length} blocos',
            ),
          if (total > 0) ...[
            const SizedBox(height: 8),
            SmoothProgress(done / total, label: 'Plano de hoje'),
            const SizedBox(height: 8),
            _Trail(items, next: next, onReturn: onReturn),
          ],
          if (!desktop)
            TextButton(
              onPressed: () => GoRouter.of(c).go('/plano'),
              child: const Text('Abrir cronograma'),
            ),
        ],
      ],
    );
    if (!desktop) return body;
    // No desktop o cartão estica até o fim do cartão ao lado: a semana fica
    // no topo e a ação desce para a base.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [header, body],
    );
  }
}

class _PlanControl extends StatelessWidget {
  const _PlanControl({
    this.onSaved,
    this.initialMinutes,
    this.label,
    this.enabled = true,
  });
  final VoidCallback? onSaved;
  final List<int>? initialMinutes;
  final String? label;
  final bool enabled;
  @override
  Widget build(BuildContext c) {
    final goal = GoalScope.of(c).goal, planner = c.s.planner;
    if (planner.loading || planner.busy) return const LinearProgressIndicator();
    if (planner.failed) {
      return c.action('Recarregar plano', () => planner.load(goal));
    }
    if (goal == null || goal.levels.isEmpty) {
      return c.action(
        goal == null ? 'Definir objetivo' : 'Escolher matérias',
        () => openGoalForm(c),
      );
    }
    final today = planDay(c.s.now());
    final old = planner.latest;
    if (goal.examDate != null && !today.isBefore(planDay(goal.examDate!))) {
      return c.action('Atualizar data da prova', () => openGoalForm(c));
    }
    final active = old != null && covers(old, today);
    return c.action(
      label ??
          (active
              ? 'Ajustar semana'
              : old == null
              ? 'Criar cronograma'
              : 'Planejar próxima semana'),
      !enabled
          ? null
          : () async {
              final revision = planner.revision;
              final previous = old?.routine;
              PlanRoutine? draft = previous == null
                  ? null
                  : (
                      profile: previous.profile,
                      fixedWeekdays: previous.fixedWeekdays,
                      reviewOnly: active && previous.reviewOnly,
                    );
              while (c.mounted && revision == planner.revision) {
                final routine = await c.push<PlanRoutine>(
                  PlanSetupScreen(
                    subjects: {
                      for (final id in goal.levels.keys)
                        id: GoalScope.of(c).subjectName(id),
                    },
                    initial: draft,
                    initialMinutes: draft == null ? initialMinutes : null,
                  ),
                );
                if (!c.mounted || routine == null) return;
                final inventory = await planner.inventory(goal);
                if (!c.mounted) return;
                if (inventory == null) {
                  c.message('Não foi possível ler o acervo. Tente novamente.');
                  return;
                }
                final proposal = buildPlan(
                  goal: goal,
                  routine: routine,
                  now: c.s.now(),
                  inventory: inventory,
                  previous: old,
                  history: planner.allBlocks,
                );
                if (await _preview(
                      c,
                      goal,
                      proposal.plan,
                      revision,
                      issues: proposal.issues,
                    ) &&
                    c.mounted) {
                  onSaved?.call();
                  return;
                }
                draft = routine;
              }
            },
      icon: Icons.calendar_month_outlined,
      soft: active,
    );
  }
}

Future<bool> _preview(
  BuildContext c,
  Goal goal,
  SavedPlan plan,
  int revision, {
  List<StudyCalendarIssue> issues = const [],
  String? notice,
}) async {
  final planner = c.s.planner;
  final days = [
    for (var i = 0; i < 7; i++) plan.startDate.add(Duration(days: i)),
  ];
  final missing = <String>{
    for (final issue in issues)
      if (issue.kind == CalendarIssueKind.missingContent &&
          issue.activity == StudyActivity.questions &&
          issue.subjectKey != null)
        GoalScope.of(c).subjectName(issue.subjectKey!),
  };
  final uncovered = <String>{
    for (final issue in issues)
      if (issue.kind == CalendarIssueKind.uncoveredTopic) ?issue.topic,
  };
  final conflict = issues.any(
    (i) =>
        i.kind == CalendarIssueKind.outsideAvailability ||
        i.kind == CalendarIssueKind.overlappingReservations,
  );
  final ok = await c.push<bool>(
    PlanPreviewScreen(
      content: (ctx) {
        final warnings = <Widget>[
          ctx.label('${_date(days.first)} a ${_date(days.last)}'),
          if (notice != null) ctx.label(notice),
          if (issues.any((i) => i.kind == CalendarIssueKind.emergency))
            ctx.hint(emergencyMessage),
          for (final issue in issues.where(
            (i) => i.kind == CalendarIssueKind.contentDeficit,
          ))
            ctx.hint(feasibilityMessage(issue.minutes!, issue.available!)),
          for (final warning in {
            for (final issue in issues)
              if (issue.kind == CalendarIssueKind.unmetGoal) ?issue.topic,
          })
            ctx.hint(warning),
          if (missing.isNotEmpty)
            ctx.hint('Sem questões no acervo para ${missing.join(", ")}.'),
          if (uncovered.isNotEmpty)
            ctx.hint(
              'Podem não caber antes da reta final: ${uncovered.join(", ")}.',
            ),
          if (issues.any((i) => i.kind == CalendarIssueKind.dailyCap))
            ctx.hint(dailyCapMessage),
          if (issues.any((i) => i.kind == CalendarIssueKind.fewEssayThemes))
            ctx.hint(
              'Há poucos temas de redação: alguns vão se repetir antes da prova.',
            ),
          if (conflict)
            ctx.hint(
              'Há reservas que ultrapassam o tempo disponível. Blocos fixados e concluídos serão preservados.',
            ),
          if (plan.routine.reviewOnly)
            ctx.hint(
              'Só revisão nesta semana. Sem material para revisar, o tempo fica livre.',
            ),
          if (plan.blocks.isEmpty) ctx.hint('A semana ficará sem atividades.'),
          gap,
        ];
        final cards = <Widget>[
          for (final date in days)
            ctx.panel([
              Text(
                '${weekdays[date.weekday - 1]} · ${_date(date)}',
                style: ctx.tt.titleMedium,
              ),
              if (!plan.blocks.any((b) => b.date == date))
                ctx.hint('Sem blocos'),
              for (final block in plan.blocks.where((b) => b.date == date)) ...[
                gap,
                Text(_blockTitle(ctx, block)),
                ctx.hint(_summary(block)),
              ],
            ]),
        ];
        if (!isDesktop(ctx)) return ctx.list([...warnings, ...cards]);
        return ListView(
          children: [
            ...warnings,
            for (var i = 0; i < cards.length; i += 2)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cards[i]),
                  const SizedBox(width: RitmoTokens.sectionGap),
                  Expanded(
                    child: i + 1 < cards.length
                        ? cards[i + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
          ],
        );
      },
      footer: (ctx) =>
          ctx.action('Aplicar cronograma', () => Navigator.pop(ctx, true)),
    ),
  );
  if (ok != true || !c.mounted) return false;
  final saved = await planner.save(goal, plan, revision);
  if (c.mounted) {
    c.message(
      saved
          ? 'Cronograma salvo no aparelho.'
          : 'O plano não foi salvo. Confira a versão atual e tente novamente.',
    );
  }
  return saved;
}

IconData _activityIcon(StudyActivity a) => switch (a) {
  StudyActivity.questions => Icons.bolt_outlined,
  StudyActivity.theory => Icons.menu_book_outlined,
  StudyActivity.review => Icons.replay,
  StudyActivity.flashcards => Icons.style_outlined,
  StudyActivity.mockExam => Icons.timer_outlined,
  StudyActivity.essay => Icons.edit_outlined,
  StudyActivity.freeStudy => Icons.schedule,
  StudyActivity.rubric => Icons.checklist,
  StudyActivity.grading => Icons.rate_review_outlined,
  StudyActivity.rewrite => Icons.edit_note,
  StudyActivity.strategy => Icons.flag_outlined,
};

/// O dia como uma trilha: os blocos na ordem, ligados por uma linha que fica
/// cheia nos trechos concluídos. O próximo bloco aparece preenchido.
class _Trail extends StatelessWidget {
  const _Trail(this.blocks, {this.next, required this.onReturn});
  final Future<void> Function() onReturn;
  final List<StudyCalendarBlock> blocks;
  final StudyCalendarBlock? next;

  @override
  Widget build(BuildContext c) {
    final look = RitmoTokens.of(c);
    bool done(int i) =>
        i >= 0 &&
        i < blocks.length &&
        blocks[i].state == CalendarBlockState.completed;
    Widget segment(int from) => Expanded(
      child: from < 0 || from >= blocks.length - 1
          ? const SizedBox.shrink()
          : ColoredBox(
              color: done(from) && done(from + 1)
                  ? look.onCompletedContainer
                  : c.colors.outlineVariant,
            ),
    );
    return Column(
      children: [
        for (final (i, b) in blocks.indexed)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Positioned(
                    left: 21,
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [segment(i - 1), segment(i)],
                    ),
                  ),
                  InkWell(
                    onTap: () async {
                      await _blockActions(c, b);
                      if (c.mounted) await onReturn();
                    },
                    borderRadius: BorderRadius.circular(
                      RitmoTokens.actionRadius,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          IconBadge(
                            done(i)
                                ? Icons.check_rounded
                                : b.state == CalendarBlockState.fixed
                                ? Icons.push_pin_outlined
                                : _activityIcon(b.activity),
                            color: done(i)
                                ? look.onCompletedContainer
                                : c.tone(b.activity.index % 5),
                            solid: done(i) || identical(b, next),
                          ),
                          gapX,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_blockTitle(c, b), style: c.tt.titleSmall),
                                c.hint(_summary(b)),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: c.colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (trailSessions(b).isNotEmpty && !done(i))
                _TrailSessionButton(
                  key: ValueKey(b),
                  block: b,
                  onReturn: onReturn,
                ),
            ],
          ),
      ],
    );
  }
}

Future<void> _startBlock(BuildContext c, StudyCalendarBlock b) async {
  final s = c.s;
  final subject = blockPracticeSubject(b);
  if (b.activity == StudyActivity.review) {
    final bank = await _readPracticeBank(c);
    if (!c.mounted) return;
    if (bank == null) {
      c.message('Não consegui abrir o acervo. Tente novamente.');
      return;
    }
    if (!hasReviewMaterial(b, bank)) {
      c.message(_nothingToReview);
      return;
    }
    // Correção, erros e reforço abrem o caderno de todas as matérias.
    if (b.subjectKey == wholeExamKey) {
      await c.push(const BankPracticeScreen(mode: 'errors'));
      return;
    }
  }
  switch (b.activity) {
    case StudyActivity.questions:
    case StudyActivity.review:
      await c.push(
        BankPracticeScreen(
          initialSubject: subject,
          initialTopic: b.topic,
          mode: b.activity == StudyActivity.review ? 'errors' : 'practice',
          strictTopic: true,
        ),
      );
    case StudyActivity.flashcards:
      await c.push(
        _Cards(
          scope: (activity: b.activity, subjectKey: subject, topic: b.topic),
        ),
      );
    case StudyActivity.essay:
      final index = entries('TEMAS').indexWhere((e) => e['t'] == b.topic);
      if (index < 0) {
        c.message('Este tema não está disponível.');
        return;
      }
      if (s.solo != null && s.solo!.topic != index) {
        c.message(
          'Há outra redação em andamento. Termine a anterior na oficina.',
        );
        return;
      }
      s.solo ??= Essay(index, b.minutes);
      await c.push(_EssayView(s.solo!));
    case StudyActivity.theory:
    case StudyActivity.freeStudy:
      if ((s.freeStart != null || s.freeSeconds > 0) &&
          s.freeSubject != b.subjectKey) {
        c.message('Encerre o cronômetro da outra matéria no estudo livre.');
        return;
      }
      s.freeSubject = b.subjectKey;
      await c.push(_Free(block: b));
    case StudyActivity.mockExam:
      await _openMock(
        c,
        block: b,
        initial: switch (b.topic) {
          diagnosticTopic => MockKind.diagnostic,
          miniMockTopic => MockKind.mini,
          _ => MockKind.full,
        },
      );
    // Feitos no papel: o motivo do bloco já é o roteiro.
    case StudyActivity.rubric:
    case StudyActivity.grading:
    case StudyActivity.rewrite:
    case StudyActivity.strategy:
      c.message(b.reason ?? _kind(b.activity));
  }
}

String _mockBlockKey(StudyCalendarBlock b) =>
    '${b.date.toIso8601String().substring(0, 10)}#${b.startMinute}';

/// Abre o simulado. Ao finalizar, conclui o bloco que o originou, mesmo que
/// a prova tenha sido retomada por outra tela, e oferece refazer a semana.
Future<void> _openMock(
  BuildContext c, {
  StudyCalendarBlock? block,
  MockKind? initial,
}) async {
  // A tela de origem pode ser reconstruída enquanto a prova está aberta.
  final root = Navigator.of(c, rootNavigator: true).context;
  MockSession? done;
  Future<bool>? completing;
  await DesktopNavigation.push<void>(
    c,
    MockHubScreen(
      planBlock: block == null ? null : _mockBlockKey(block),
      minutes: block?.minutes,
      initial: initial,
      onFinished: (session) {
        done = session;
        completing = _completeMockBlock(root, session);
      },
    ),
  );
  if (done == null) return;
  final completed = await completing!;
  if (!root.mounted) return;
  if (completed) {
    root.message('Simulado concluído no cronograma.');
  } else if (block != null || done!.planBlock != null) {
    root.message(
      'Simulado salvo. O bloco do cronograma não foi marcado: ele é de outro '
      'dia ou pede outro tipo de simulado.',
    );
  }
  await _offerReplan(root);
}

Future<bool> _completeMockBlock(BuildContext c, MockSession session) async {
  final planner = c.s.planner, goal = GoalScope.of(c).goal;
  final plan = planner.latest;
  if (session.planBlock == null ||
      session.goalId != goal?.id ||
      goal == null ||
      plan == null) {
    return false;
  }
  final today = planDay(c.s.now());
  final block = plan.blocks
      .where(
        (b) =>
            b.activity == StudyActivity.mockExam &&
            b.state != CalendarBlockState.completed &&
            !b.date.isAfter(today) &&
            _mockBlockKey(b) == session.planBlock,
      )
      .firstOrNull;
  if (block == null) return false;
  return _saveCompletedBlock(planner, goal, plan, block);
}

Future<bool> _saveCompletedBlock(
  PlanController planner,
  Goal goal,
  SavedPlan plan,
  StudyCalendarBlock block,
) async {
  final edit = completePlanBlock(plan.blocks, (
    date: block.date,
    startMinute: block.startMinute,
  ));
  if (edit.conflict != null) return false;
  return planner.save(
    goal,
    SavedPlan(
      goalId: plan.goalId,
      routine: plan.routine,
      startDate: plan.startDate,
      blocks: edit.blocks,
      nextCursor: plan.nextCursor,
    ),
    planner.revision,
  );
}

Future<void> _offerReplan(BuildContext c) async {
  final planner = c.s.planner, goal = GoalScope.of(c).goal;
  final plan = planner.latest, now = c.s.now();
  if (goal == null ||
      plan == null ||
      !covers(plan, now) ||
      (goal.examDate != null &&
          !planDay(now).isBefore(planDay(goal.examDate!)))) {
    return;
  }
  final yes = await showAppDialog<bool>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: const Text('Ajustar os próximos dias?'),
      content: const Text(
        'O cronograma pode usar o resultado do simulado para dar mais tempo '
        'ao que você errou. Você vê a prévia antes de aplicar.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Agora não'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Ver prévia'),
        ),
      ],
    ),
  );
  if (yes != true || !c.mounted) return;
  final revision = planner.revision;
  final inventory = await planner.inventory(goal);
  if (!c.mounted) return;
  if (inventory == null) {
    c.message('Não foi possível ler o acervo. Tente novamente.');
    return;
  }
  final proposal = buildPlan(
    goal: goal,
    routine: plan.routine,
    now: now,
    inventory: inventory,
    previous: plan,
    history: planner.allBlocks,
  );
  await _preview(c, goal, proposal.plan, revision, issues: proposal.issues);
}

Future<void> _blockActions(BuildContext c, StudyCalendarBlock b) async {
  final planner = c.s.planner,
      goal = GoalScope.of(c).goal,
      plan = planner.latest;
  if (plan == null || goal == null || planner.busy) return;
  final today = planDay(c.s.now()), revision = planner.revision;
  final hasTrailSessions = b.date == today && trailSessions(b).isNotEmpty;
  final canEdit =
      plan.blocks.contains(b) && b.state != CalendarBlockState.completed;
  final fixed = b.state == CalendarBlockState.fixed;
  final last = plan.startDate.add(const Duration(days: 6));
  final choice = await showAppBottomSheet<String>(
    context: c,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ctx.label(_blockTitle(ctx, b)),
            ctx.hint(_summary(b)),
            if (_script(b.activity) case final script?) ctx.hint(script),
            gap,
            if (hasTrailSessions && canEdit)
              ctx.hint('Comece as sessões deste bloco na Trilha do Hoje.')
            else
              ctx.action(
                'Iniciar atividade',
                () => Navigator.pop(ctx, 'start'),
              ),
            if (canEdit) ...[
              if (!b.date.isAfter(today) && !hasTrailSessions)
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: const Text('Marcar como concluído'),
                  onTap: () => Navigator.pop(ctx, 'done'),
                ),
              ListTile(
                leading: const Icon(Icons.push_pin_outlined),
                title: Text(fixed ? 'Desafixar' : 'Fixar ao reorganizar'),
                onTap: () => Navigator.pop(ctx, 'pin'),
              ),
              if (b.date.isBefore(last) && !today.isAfter(last))
                ListTile(
                  leading: const Icon(Icons.event_repeat),
                  title: const Text('Adiar para outro dia'),
                  onTap: () => Navigator.pop(ctx, 'later'),
                ),
            ],
          ],
        ),
      ),
    ),
  );
  if (!c.mounted || choice == null) return;
  if (choice == 'start') {
    await _startBlock(c, b);
    return;
  }
  final key = (date: b.date, startMinute: b.startMinute);
  final PlanEditResult edit;
  String? notice;
  if (choice == 'later') {
    final dates = [
      for (
        var d = b.date.add(const Duration(days: 1));
        !d.isAfter(last);
        d = d.add(const Duration(days: 1))
      )
        if (!d.isBefore(today)) d,
    ];
    final destination = await showAppBottomSheet<DateTime>(
      context: c,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final d in dates)
              ListTile(
                title: Text('${weekdays[d.weekday - 1]} · ${_date(d)}'),
                subtitle: Text(
                  '${plan.routine.profile.availableOn(d, examDate: goal.examDate)} min previstos no dia',
                ),
                onTap: () => Navigator.pop(ctx, d),
              ),
          ],
        ),
      ),
    );
    if (destination == null || !c.mounted) return;
    edit = previewPostponePlanBlock(
      plan.blocks,
      key,
      destination: destination,
      startDate: plan.startDate,
      today: today,
      routine: plan.routine,
      examDate: goal.examDate,
      allowSwap: true,
    );
    if (edit.conflict == null) {
      final swapped = edit.blocks
          .where(
            (candidate) =>
                candidate.date == b.date &&
                candidate.startMinute == b.startMinute,
          )
          .firstOrNull;
      notice = swapped == null
          ? 'Adiar ${_blockTitle(c, b)} para ${_date(destination)}. Confira os novos blocos.'
          : 'Dia cheio. Trocar ${_blockTitle(c, b)} de ${_date(b.date)} por ${_blockTitle(c, swapped)} de ${_date(destination)}?';
    }
  } else {
    edit = choice == 'done'
        ? completePlanBlock(plan.blocks, key)
        : setPlanBlockFixed(plan.blocks, key, fixed: !fixed);
  }
  if (edit.conflict != null) {
    c.message(
      'Não há espaço compatível nesta semana. Ajuste a rotina ou escolha outro dia.',
    );
    return;
  }
  final next = SavedPlan(
    goalId: plan.goalId,
    routine: plan.routine,
    startDate: plan.startDate,
    blocks: edit.blocks,
    nextCursor: plan.nextCursor,
  );
  if (choice == 'later') {
    await _preview(c, goal, next, revision, notice: notice);
    return;
  }
  final saved = await planner.save(goal, next, revision);
  if (c.mounted) {
    c.message(
      saved
          ? choice == 'done'
                ? 'Atividade concluída.'
                : fixed
                ? 'Bloco desafixado.'
                : 'Bloco fixado.'
          : 'O plano mudou. Tente novamente.',
    );
  }
}

Future<bool> _exchangePlan(BuildContext c) async {
  final goals = GoalScope.of(c), planner = c.s.planner, goal = goals.goal;
  if (goal == null || goal.id == null || goal.levels.isEmpty) return false;
  final revision = planner.revision, old = planner.latest;
  final names = {
    for (final s in goals.subjects)
      if (goal.levels.containsKey(s.id)) s.id: s.name,
  };
  if (names.length != goal.levels.length) {
    c.message('Confira as matérias do objetivo antes de importar.');
    return false;
  }
  final inventory = await planner.inventory(goal);
  if (!c.mounted) return false;
  if (inventory == null) {
    c.message('Não foi possível abrir o acervo. Tente novamente.');
    return false;
  }
  String? text, warning;
  if (old != null) {
    try {
      text = encodeTemplate(old, names);
    } on FormatException catch (e) {
      warning = 'Não foi possível exportar. ${e.message}';
    }
  } else {
    warning = 'Para exportar seu próprio modelo, primeiro crie um cronograma.';
  }
  final prompt = externalPlanPrompt(names, inventory, text);
  String? error;
  var input = '', adapt = false;
  final prior = old?.routine;
  PlanRoutine? routine = prior == null
      ? null
      : (
          profile: prior.profile,
          fixedWeekdays: prior.fixedWeekdays,
          reviewOnly: prior.reviewOnly && covers(old!, c.s.now()),
        );
  while (c.mounted && planner.revision == revision && goals.goal == goal) {
    if (!c.mounted) return false;
    final pick = await c.push<({String text, bool adapt})>(
      PlanExchangeScreen(
        templateText: text,
        assistantPrompt: prompt,
        initialText: input,
        initialAdapt: adapt,
        initialError: error,
        exportWarning: warning,
        shareFile: sharePlanFile,
        pickFile: pickPlanFile,
        listAssistants: listAssistantApps,
        openAssistant: sendToAssistant,
        validate: (raw) {
          try {
            final model = decodeTemplate(raw);
            if (model.blocks.isEmpty) return 'O modelo não tem atividades.';
            return null;
          } on FormatException catch (e) {
            return e.message;
          }
        },
      ),
    );
    if (pick == null || !c.mounted) return false;
    input = pick.text;
    adapt = pick.adapt;
    error = null;
    if (adapt) {
      routine = await c.push<PlanRoutine>(
        PlanSetupScreen(subjects: names, initial: routine),
      );
      if (!c.mounted) return false;
      if (routine == null) continue;
    }
    try {
      final result = importWeek(
        template: decodeTemplate(input),
        goal: goal,
        names: names,
        inventory: inventory,
        now: c.s.now(),
        previous: old,
        adaptTo: adapt ? routine : null,
      );
      final notice = [
        'Os blocos pendentes desta semana serão substituídos. Os fixados e concluídos ficam no plano.',
        if (result.adjusted > 0) 'Blocos realocados: ${result.adjusted}.',
        if (result.skipped > 0)
          'Blocos do modelo não adicionados: ${result.skipped}. Confira os dias e o tempo disponível.',
      ].join(' ');
      if (await _preview(c, goal, result.plan, revision, notice: notice)) {
        return true;
      }
    } on FormatException catch (e) {
      error = e.message;
    }
  }
  return false;
}

class _HomeWeek extends StatelessWidget {
  const _HomeWeek({required this.today});
  final DateTime today;
  @override
  Widget build(BuildContext c) {
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return Row(
      children: [
        for (final (index, name) in [
          'Seg',
          'Ter',
          'Qua',
          'Qui',
          'Sex',
          'Sáb',
          'Dom',
        ].indexed)
          Expanded(
            child: Builder(
              builder: (context) {
                final date = monday.add(Duration(days: index));
                final selected = DateUtils.isSameDay(date, today);
                final planned = c.s.planner.onDay(date).isNotEmpty;
                return Semantics(
                  label: MaterialLocalizations.of(c).formatFullDate(date),
                  selected: selected,
                  child: Container(
                    decoration: BoxDecoration(
                      color: selected ? c.colors.primaryContainer : null,
                      borderRadius: BorderRadius.circular(
                        RitmoTokens.actionRadius,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        Text(
                          name,
                          style: c.tt.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text('${date.day}', style: c.tt.titleSmall),
                        const SizedBox(height: 4),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: planned ? c.colors.primary : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
