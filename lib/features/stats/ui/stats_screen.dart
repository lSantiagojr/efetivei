import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';
import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/action_button.dart';
import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/icon_badge.dart';
import '../../../app/widgets/option_tile.dart';
import '../../../app/widgets/smooth_progress.dart';
import '../../../core/actions/actions.dart';
import '../../catalog/data/catalog_asset.dart';
import '../../goal/ui/goal_prompt.dart';
import '../../goal/ui/goal_scope.dart';
import '../../mock/domain/mock_exam.dart';
import '../../planner/data/local_planning.dart' show bankSubjects;
import '../../questions/data/practice_store.dart';
import '../../study/ui/screens.dart' show BankPracticeScreen, StudyScope;
import '../domain/stats_history.dart';
import '../domain/study_stats.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, this.footer = const []});

  final List<Widget> footer;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StudyStats? report;
  bool loading = false, failed = false, missingTimes = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loading && !failed && report == null) _load();
  }

  Future<void> _load() async {
    final session = StudyScope.of(context);
    final goals = GoalScope.of(context);
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final result = await session.registry.run('practice.open', true);
      if (result case ActionSuccess(:final PracticeSnapshot value)) {
        List<MockSession>? exams = const [];
        if (value.attempts.any((a) => a.mode == 'mock')) {
          final mocks = await session.registry.run('mock.list', true);
          exams = switch (mocks) {
            ActionSuccess(value: final List<MockSession> list) => list,
            _ => null,
          };
        }
        final goal = goals.goal;
        final catalog = goal == null ? null : await loadExamCatalog();
        if (!mounted) return;
        missingTimes = exams == null;
        report = StudyStats(
          today: session.now().toLocal(),
          levels: goal?.levels ?? const {},
          subjectName: goals.subjectName,
          bank: {for (final q in value.questions) q.subjectKey: q.subjectLabel},
          answers: historyAnswers(value, exams ?? const []),
          links: goal == null || catalog == null
              ? const {}
              : bankSubjects(
                  goal,
                  catalog,
                  customNames: {
                    for (final id in goal.levels.keys)
                      id: goals.subjectName(id),
                  },
                ),
        );
      } else {
        failed = true;
      }
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _visit(Future<void> destination) async {
    await destination;
    if (mounted) await _load();
  }

  Future<void> _practice([String? key]) => _visit(
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => BankPracticeScreen(initialSubject: key),
      ),
    ),
  );

  Widget _reading(({String message, SubjectStats? focus}) reading) {
    final focus = reading.focus;
    final session = StudyScope.of(context);
    final name = session.hasOwnName
        ? session.name.trim().split(RegExp(r'\s+')).first
        : '';
    final message = reading.message;

    return AppPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            name.isEmpty
                ? message
                : '$name, ${message[0].toLowerCase()}${message.substring(1)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          ActionButton(
            onPressed: () => _practice(focus?.practiceKey),
            child: Text(
              focus == null ? 'Escolher matéria' : 'Praticar ${focus.name}',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme, text = theme.textTheme;
    final goal = GoalScope.of(context).goal;
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 10),
      child: Semantics(
        header: true,
        child: Text(title, style: text.titleMedium),
      ),
    );
    Widget note(String message) => Text(
      message,
      style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
    );
    Widget retry() =>
        TextButton(onPressed: _load, child: const Text('Tentar novamente'));
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Estatísticas'),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                RitmoTokens.pageInset,
                12,
                RitmoTokens.pageInset,
                28,
              ),
              children: [
                if (loading && report == null)
                  if (Motion.of(context) == Duration.zero)
                    const Text('Carregando respostas…')
                  else
                    const LinearProgressIndicator(
                      semanticsLabel: 'Carregando respostas',
                    )
                else if (failed) ...[
                  const Text('Não foi possível carregar suas respostas.'),
                  retry(),
                ] else if (report case final data?) ...[
                  _reading(data.reading),
                  _Summary(
                    data.overall,
                    data.subjects.isEmpty
                        ? 'Todas as matérias'
                        : goal?.title ?? 'Meu objetivo',
                  ),
                  if (data.subjects.isEmpty) ...[
                    note(
                      'Escolha as matérias do seu objetivo para receber sugestões.',
                    ),
                    ActionButton(
                      onPressed: () => _visit(openGoalForm(context)),
                      child: const Text('Definir objetivo'),
                    ),
                    TextButton(
                      onPressed: _practice,
                      child: const Text('Abrir treino'),
                    ),
                  ] else if (data.suggestions.isNotEmpty) ...[
                    heading('Próximo treino'),
                    note(
                      'Prioridade pelo nível informado e pelos acertos sem chute.',
                    ),
                    for (final (index, subject) in data.suggestions.indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: OptionTile(
                          leading: IconBadge(
                            index == 0
                                ? Icons.flag_outlined
                                : Icons.play_arrow_rounded,
                            color: colors.primary,
                            solid: index == 0,
                            size: 36,
                          ),
                          onTap: () => _practice(subject.practiceKey),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Treinar ${subject.name}',
                                style: text.titleSmall,
                              ),
                              note(
                                subject.score.total == 0
                                    ? 'Primeiro treino'
                                    : subject.score.accuracy == null
                                    ? 'Complete 10 respostas'
                                    : 'Acertos sem chute: ${subject.score.confidentCorrect} de ${subject.score.total}',
                              ),
                            ],
                          ),
                        ),
                      ),
                  ] else ...[
                    note('Ainda não há questões para estas matérias.'),
                    TextButton(
                      onPressed: () => _visit(openGoalForm(context)),
                      child: const Text('Ajustar matérias'),
                    ),
                  ],
                  if (data.subjects.isNotEmpty) ...[
                    heading('Matérias do objetivo'),
                    _Group([
                      for (final s in data.subjects.values)
                        _Result(
                          s.name,
                          s.score,
                          subject: true,
                          available: s.available,
                        ),
                    ]),
                  ],
                  if (data.overall.total > 0) ...[
                    heading('Evolução semanal'),
                    _Group([
                      for (final week in data.weeks.entries)
                        _Result(
                          week.key == data.weeks.keys.last
                              ? 'Esta semana'
                              : 'Semana de ${week.key.day}/${week.key.month}',
                          week.value,
                        ),
                    ]),
                    heading('Por modalidade'),
                    _Group([
                      for (final mode in StudyMode.values)
                        _Result(switch (mode) {
                          StudyMode.practice => 'Treino',
                          StudyMode.mock => 'Simulado',
                          StudyMode.room => 'Sala',
                        }, data.modes[mode]!),
                    ]),
                    heading('Tempo médio por resposta'),
                    if (missingTimes) ...[
                      note('Não foi possível ler os tempos dos simulados.'),
                      retry(),
                    ] else if (data.overall.meanSeconds case final seconds?)
                      Text(
                        '$seconds s · ${data.overall.timed} com tempo registrado em simulados',
                      )
                    else
                      note(
                        'A média aparece após um simulado com tempo registrado.',
                      ),
                  ],
                ],
                ...widget.footer,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.score, this.title);
  final Score score;
  final String title;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppPanel(
      padding: EdgeInsets.zero,
      radius: RitmoTokens.heroRadius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 104,
            child: SvgPicture.asset(
              'assets/ritmo.svg',
              fit: BoxFit.fill,
              excludeFromSemantics: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                const SizedBox(height: 6),
                if (score.total == 0)
                  const Text(
                    'Responda no treino, no simulado ou na sala para acompanhar seus acertos.',
                  )
                else ...[
                  Text(
                    '${score.correct} de ${score.total} acertos',
                    style: text.headlineSmall,
                  ),
                  if (score.percent case final percent?)
                    Text('$percent% de acerto'),
                  const SizedBox(height: 8),
                  Text(
                    'Chutes: ${score.guesses} · Certos: ${score.correctGuesses}',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.items);
  final List<Widget> items;
  @override
  Widget build(BuildContext context) => AppPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const Divider(height: 28),
          item,
        ],
      ],
    ),
  );
}

class _Result extends StatelessWidget {
  const _Result(
    this.name,
    this.score, {
    this.subject = false,
    this.available = true,
  });
  final String name;
  final Score score;
  final bool subject, available;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: text.titleSmall),
          if (score.total == 0)
            const Text('Sem respostas')
          else
            Text(
              '${score.correct} de ${score.total} acertos${score.percent == null ? "" : " · ${score.percent}%"}',
            ),
          if (score.accuracy case final rate?) ...[
            const SizedBox(height: 8),
            ExcludeSemantics(child: SmoothProgress(rate)),
          ] else if (subject)
            Text(
              'Ainda é cedo para avaliar. Mínimo de 10 respostas.',
              style: text.bodySmall,
            ),
          if (!available) Text('Sem questões no banco', style: text.bodySmall),
        ],
      ),
    );
  }
}
