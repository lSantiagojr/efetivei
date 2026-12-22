part of 'screens.dart';

int _finishedSessions(BuildContext c, StudyCalendarBlock block) {
  final goal = GoalScope.of(c).goal;
  if (goal?.id == null) return 0;
  return c.s.completedTrailSessions(
    block.date,
    trailBlockKey(planKey(goal!), block),
  );
}

class _TrailSessionButton extends StatefulWidget {
  const _TrailSessionButton({
    super.key,
    required this.block,
    required this.onReturn,
  });
  final Future<void> Function() onReturn;
  final StudyCalendarBlock block;

  @override
  State<_TrailSessionButton> createState() => _TrailSessionButtonState();
}

class _TrailSessionButtonState extends State<_TrailSessionButton> {
  bool _opening = false;

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final durations = trailSessions(block);
    final count = _finishedSessions(context, block);
    if (count >= durations.length) {
      return context.hint('Todas as sessões concluídas');
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: PressFeedback(
        onPressed: _opening ? null : () => _start(count, durations),
        builder: (press) => TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: press,
          child: Text('Começar sessão ${count + 1} de ${durations.length}'),
        ),
      ),
    );
  }

  Future<void> _start(int index, List<int> durations) async {
    setState(() => _opening = true);
    try {
      await _startTrailSession(context, widget.block, index, durations);
      if (mounted) await widget.onReturn();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }
}

Future<void> _startTrailSession(
  BuildContext context,
  StudyCalendarBlock block,
  int index,
  List<int> durations,
) async {
  final session = context.s;
  final goals = GoalScope.of(context);
  final goal = goals.goal;
  if (goal == null || goal.id == null) return;
  final root = Navigator.of(context, rootNavigator: true).context;
  final goalKey = planKey(goal);
  final key = trailBlockKey(goalKey, block);
  await _playTrailSession(
    root,
    session,
    block,
    durations[index],
    onSubmitted: () async {
      session.recordTrailSession(block.date, key, index);
      if (index + 1 < durations.length || goals.goal != goal) return;
      final planner = session.planner;
      final plan = planner.latest;
      if (plan == null || plan.goalId != goal.id) return;
      final current = plan.blocks
          .where((candidate) => trailBlockKey(goalKey, candidate) == key)
          .firstOrNull;
      if (current == null || current.state == CalendarBlockState.completed) {
        return;
      }
      final done = await _saveCompletedBlock(planner, goal, plan, current);
      if (!done && root.mounted) {
        root.message('Sessões registradas. Confira o cronograma atualizado.');
      }
    },
  );
}

Future<void> _playTrailSession(
  BuildContext c,
  Session session,
  StudyCalendarBlock block,
  int minutes, {
  required Future<void> Function() onSubmitted,
}) async {
  final title = _blockTitle(c, block);
  final bank = await _readPracticeBank(c);
  if (!c.mounted) return;
  if (bank == null) {
    c.message('Não consegui abrir o acervo. Tente novamente.');
    return;
  }
  if (block.activity == StudyActivity.review &&
      !hasReviewMaterial(block, bank)) {
    c.message(_nothingToReview);
    return;
  }
  final mode = block.activity == StudyActivity.review ? 'errors' : 'practice';
  final queue = block.subjectKey == wholeExamKey
      ? PracticeQueue(bank, mode, const [])
      : PracticeQueue.topic(
          bank,
          mode,
          subject: blockPracticeSubject(block),
          topic: block.topic,
        );
  var items = queue.start(queue.rows, session.random);
  if (items.isEmpty) {
    c.message('Ainda não há questões para esta sessão. Veja o cronograma.');
    return;
  }
  final start = await showAppDialog<bool>(
    context: c,
    animationStyle: MediaQuery.disableAnimationsOf(c)
        ? AnimationStyle.noAnimation
        : null,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(
        [
          if (block.subjectKey != wholeExamKey) ?block.topic,
          '${items.length} questões · $minutes min de tempo total',
        ].join('\n'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Iniciar treino'),
        ),
      ],
    ),
  );
  if (start != true || !c.mounted) return;
  final startedAt = session.now();
  final deadline = startedAt.add(Duration(minutes: minutes));
  final requiredQuestions = items.map((item) => item.id).toSet();
  final seen = <String>{}, favorites = <String, bool>{};
  var submitted = false;
  while (c.mounted && session.now().isBefore(deadline) && items.isNotEmpty) {
    seen.addAll(items.map((item) => item.id));
    final round = QuestionRound(
      questions: [
        for (final item in items)
          (
            id: item.id,
            subject: item.subjectKey,
            subjectLabel: item.subjectLabel,
            topic: item.topic,
            details: queue.details(item),
          ),
      ],
      mode: CorrectionMode.atEnd,
      newAttemptId: const Uuid().v4,
      deadline: deadline,
    );
    final next = await _openTrailPlayer(
      c,
      QuestionPlayerScreen(
        round: round,
        clock: session.now,
        firstName: session.hasOwnName
            ? session.name.trim().split(RegExp(r'\s+')).first
            : null,
        avatar: session.avatar == null ? null : MemoryImage(session.avatar!),
        isFavorite: (id) =>
            favorites[id] ?? queue.snapshot.byId[id]?.bookmarked ?? false,
        setFavorite: (id, enabled) async {
          final result = await session.registry.run('practice.bookmark', (
            questionId: id,
            enabled: enabled,
          ));
          if (result is! ActionSuccess) return false;
          favorites[id] = enabled;
          return true;
        },
        saveAnswer: (_) async => null,
        submitAnswers: (answers) async {
          final result = await session.registry.run('practice.submit_round', [
            for (final answer in answers)
              (
                id: answer.id,
                questionId: answer.questionId,
                choice: answer.choice,
                mode: queue.mode,
              ),
          ]);
          if (result is! ActionSuccess<List<bool>> ||
              result.value.length != answers.length) {
            return null;
          }
          return result.value;
        },
        onDelivered: (deliveredAt) async {
          if (submitted) return null;
          requiredQuestions.removeAll([
            for (final entry in round.entries)
              if (entry.correct != null) entry.question.id,
          ]);
          final timeNeeded = trailTimeNeeded(
            minutes,
            deliveredAt.difference(startedAt),
          );
          if (requiredQuestions.isEmpty || timeNeeded == Duration.zero) {
            submitted = true;
            await onSubmitted();
            return null;
          }
          final questions = requiredQuestions.length;
          final remaining = formatClock(
            (timeNeeded.inMilliseconds + 999) ~/ 1000,
          );
          return 'A sessão ainda não contou. '
              'Falta responder ${questions == 1 ? '1 questão' : '$questions questões'} '
              'ou usar mais $remaining do tempo da sessão.';
        },
      ),
    );
    items = switch (next) {
      RoundNext.retryIncorrect => [
        for (final item in items)
          if (round.incorrectIds.contains(item.id)) item,
      ],
      RoundNext.more => [
        ...queue.start(
          queue.rows.where((q) => !seen.contains(q.id)).toList(),
          session.random,
        ),
        ...queue.start(
          queue.rows.where((q) => seen.contains(q.id)).toList(),
          session.random,
        ),
      ].take(10).toList(),
      RoundNext.changeContent || null => [],
    };
  }
}

Future<RoundNext?> _openTrailPlayer(
  BuildContext c,
  QuestionPlayerScreen player,
) {
  if (!MediaQuery.disableAnimationsOf(c)) return c.push<RoundNext>(player);
  return Navigator.of(c, rootNavigator: true).push<RoundNext>(
    PageRouteBuilder(
      pageBuilder: (_, _, _) => player,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    ),
  );
}
