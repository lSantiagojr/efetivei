import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';
import '../../../app/layout/desktop_split.dart';
import '../../../app/layout/desktop_navigation.dart';
import '../../../app/widgets/action_button.dart';
import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/smooth_progress.dart';
import '../../questions/ui/widgets/answer_summary.dart';
import '../../questions/ui/widgets/report_colors.dart';
import '../../questions/ui/widgets/subject_report.dart';

import '../../../core/actions/actions.dart';
import '../../goal/ui/goal_scope.dart';
import '../../questions/data/practice_store.dart';
import '../../questions/domain/practice_queue.dart' show PracticeQuestion;
import '../../questions/ui/round_ending.dart';
import '../../study/ui/study_scope.dart';
import '../domain/mock_exam.dart';
import 'mock_format.dart';
import 'widgets/question_view.dart';

/// Resultado de um simulado encerrado. [fresh] indica que ele acabou de ser
/// finalizado: só então [onFinished] é chamado, uma vez, para o cronograma.
class MockResultScreen extends StatefulWidget {
  const MockResultScreen({
    super.key,
    required this.session,
    this.onFinished,
    this.fresh = false,
    this.timedOut = false,
  });
  final MockSession session;
  final ValueChanged<MockSession>? onFinished;
  final bool fresh, timedOut;

  @override
  State<MockResultScreen> createState() => _MockResultScreenState();
}

class _MockResultScreenState extends State<MockResultScreen> {
  PracticeSnapshot? _bank;
  bool _loaded = false, _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.fresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFinished?.call(widget.session);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    final result = await StudyScope.of(context).registry
        .run('practice.open', true);
    if (!mounted) return;
    if (result case ActionSuccess(:final value)) {
      setState(() => _bank = value as PracticeSnapshot);
    } else {
      setState(() => _failed = true);
    }
  }

  String _subject(String key) {
    for (final q in _bank?.questions ?? const <PracticeQuestion>[]) {
      if (q.subjectKey == key) return q.subjectLabel;
    }
    return GoalScope.of(context).subjectName(key);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = StudyScope.of(context);
    final photo = profile.avatar;
    final session = widget.session, result = MockResult(session);
    final total = result.total, minimums = result.reachedMinimums;
    final review = [
      for (final e in session.entries)
        if (!e.item.annulled && !e.correct) e,
    ];
    Widget stat(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(title, style: theme.textTheme.titleMedium),
    );
    final title = 'Resultado · ${session.title}';
    final overview = <Widget>[
      Text(originLabel(session.kind), style: theme.textTheme.labelLarge),
      if (widget.timedOut) ...[
        const SizedBox(height: 8),
        stat(
          Icons.timer_off_outlined,
          'O tempo acabou e a prova foi finalizada sozinha.',
        ),
      ],
      const SizedBox(height: 8),
      AppPanel(
        margin: EdgeInsets.zero,
        radius: RitmoTokens.highlightRadius,
        child: RoundEnding(
          correct: total.correct,
          total: total.total,
          goalReached: minimums ?? false,
          fresh: widget.fresh,
          firstName: profile.hasOwnName
              ? profile.name.trim().split(RegExp(r'\s+')).first
              : null,
          avatar: photo == null ? null : MemoryImage(photo),
        ),
      ),
      if (minimums != null) ...[
        const SizedBox(height: 12),
        stat(
          minimums ? Icons.check_circle_outline : Icons.cancel_outlined,
          minimums
              ? 'Mínimo de cada bloco atingido nesta prova.'
              : 'Mínimo não atingido em ao menos um bloco.',
        ),
        Text(
          'É só um retrato desta prova: não indica aprovação.',
          style: theme.textTheme.bodySmall,
        ),
      ],
      stat(
        Icons.timer_outlined,
        'Tempo: ${formatClock(session.elapsedSeconds)}',
      ),
      const SizedBox(height: 16),
      if (review.isEmpty)
        ActionButton(
          onPressed: () => Navigator.maybePop(context),
          child: const Text('Voltar aos simulados'),
        )
      else if (_failed) ...[
        const Text('Não consegui abrir os comentários. Vamos tentar de novo?'),
        ActionButton(
          onPressed: _load,
          child: const Text('Recarregar questões'),
        ),
      ] else
        ActionButton(
          onPressed: _bank == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        _ReviewScreen(entries: review, bank: _bank!),
                  ),
                ),
          icon: const Icon(Icons.fact_check_outlined),
          child: const Text('Revisar erros'),
        ),
    ];
    final details = <Widget>[
      section('Por bloco'),
      for (final (block, tally) in result.blocks)
        _BlockRow(block: block, tally: tally),
      section('Por matéria'),
      SubjectReport([
        for (final MapEntry(:key, :value) in result.subjects.entries)
          (label: _subject(key), correct: value.correct, total: value.total),
      ]),
      section('Resumo'),
      AnswerSummary(
        wrong: total.wrong,
        blank: total.blank,
        guessed: total.guessed,
        guessedCorrect: total.guessedCorrect,
        annulled: total.annulled,
      ),
    ];
    final desktop = isDesktop(context);
    return Scaffold(
      appBar: desktop
          ? null
          : AppBar(title: Text(title, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: desktop
            ? DesktopPage(
                title: title,
                actions: [
                  if (context
                              .getInheritedWidgetOfExactType<
                                DesktopNavigation
                              >()
                              ?.navigatorKey
                              .currentState !=
                          Navigator.of(context) &&
                      Navigator.canPop(context))
                    TextButton.icon(
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Voltar'),
                    ),
                ],
                body: ListView(
                  children: [
                    DesktopSplit(
                      leading: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: overview,
                      ),
                      trailing: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: details,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      RitmoTokens.pageInset,
                      12,
                      RitmoTokens.pageInset,
                      24,
                    ),
                    children: [...overview, ...details],
                  ),
                ),
              ),
      ),
    );
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({required this.block, required this.tally});
  final MockBlock block;
  final MockTally tally;

  @override
  Widget build(BuildContext context) {
    final reached = MockResult.reached(block, tally);
    final colors = ReportColors(context);
    final color = switch (reached) {
      null => colors.scheme.onSurfaceVariant,
      true => colors.success,
      false => colors.scheme.error,
    };
    final share = tally.total == 0 ? 0.0 : tally.correct / tally.total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    '${block.name} · ${tally.correct} de ${tally.total}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Icon(
                  reached == null
                      ? Icons.remove
                      : reached
                      ? Icons.check_circle_outline
                      : Icons.cancel_outlined,
                  color: color,
                  size: 22,
                ),
              ],
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 5,
                child: SmoothProgress(share, color: color, label: block.name),
              ),
            ),
            if (block.minimum != null)
              Text(
                reached!
                    ? 'Mínimo de ${block.minimum} atingido'
                    : 'Mínimo de ${block.minimum} não atingido',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

class _ReviewScreen extends StatelessWidget {
  const _ReviewScreen({required this.entries, required this.bank});
  final List<MockEntry> entries;
  final PracticeSnapshot bank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desktop = isDesktop(context);
    final list = ListView.separated(
      padding: desktop
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(
              RitmoTokens.pageInset,
              12,
              RitmoTokens.pageInset,
              24,
            ),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 32),
      itemBuilder: (c, i) {
        final e = entries[i];
        final d = questionDetails(e, bank);
        final options = <String, String>{
          if (d?['options'] case final Map o)
            for (final x in o.entries) x.key as String: x.value as String,
        };
        String describe(String? key) =>
            key == null ? 'Em branco' : '$key — ${options[key] ?? ''}';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Questão ${e.position + 1}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (d == null)
              const Text('Questão indisponível neste aparelho.')
            else
              QuestionView(details: d),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.cancel_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sua resposta: ${describe(e.selected)}'
                    '${e.guessed ? ' (chute)' : ''}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('Gabarito: ${describe(e.item.expected)}')),
              ],
            ),
            if (d?['explanation'] case final String text) ...[
              const SizedBox(height: 10),
              AppPanel(
                padding: const EdgeInsets.all(12),
                margin: EdgeInsets.zero,
                child: Text('Comentário: $text'),
              ),
            ],
          ],
        );
      },
    );
    return Scaffold(
      appBar: desktop ? null : AppBar(title: const Text('Revisar erros')),
      body: SafeArea(
        child: desktop
            ? DesktopPage(
                title: 'Revisar erros',
                actions: [
                  TextButton.icon(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Voltar'),
                  ),
                ],
                body: list,
              )
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: list,
                ),
              ),
      ),
    );
  }
}
