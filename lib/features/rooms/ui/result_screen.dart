import '../../../app/widgets/confetti.dart';
import '../../../app/widgets/count_up.dart';
import '../../../app/widgets/rise_in.dart';
import '../../study/ui/screens.dart' show BankPracticeScreen;
import '../domain/room_bank.dart';
import 'create_screen.dart';
import 'round_screen.dart';
import 'podium.dart';
import 'avatar.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/smooth_progress.dart';
import '../../questions/ui/widgets/answer_summary.dart';
import '../../questions/ui/widgets/subject_report.dart';
import '../../friends/domain/social.dart';
import 'controls.dart';
import '../../mock/ui/mock_format.dart';
import '../../mock/ui/widgets/question_view.dart';
import '../domain/report.dart';
import '../domain/round_controller.dart';

class ResultScreen extends StatefulWidget {
  const ResultScreen(this.round, {super.key});
  final RoundController round;
  @override
  State<ResultScreen> createState() => _ResultState();
}

class _ResultState extends State<ResultScreen> {
  late final report = RoomReport(widget.round.result!, widget.round.open);
  bool busy = false;
  String detail(Json p, {bool showGuesses = true}) {
    final ms = p['finish_ms'] ?? p['average_ms'];
    String subject(dynamic s) => s is Map ? s['subject_name'] : '$s';
    return [
      "${p['answered']} respondidas",
      if (ms != null)
        "${p['finish_ms'] == null ? 'Média' : 'Prova'} ${formatClock((ms / 1000).round())}",
      if (showGuesses && p['guesses'] != null && p['correct_guesses'] != null)
        "${p['guesses']} chutes (${p['correct_guesses']} certos)",
      if (p['longest_streak'] != null) "Sequência de ${p['longest_streak']}",
      if (p['id'] != report.me['id'] && p['best_subject'] != null)
        'Ponto forte · ${subject(p['best_subject'])}',
      if (p['id'] != report.me['id'] &&
          p['weakest_subject'] != null &&
          subject(p['weakest_subject']) != subject(p['best_subject']))
        'Revisar · ${subject(p['weakest_subject'])}',
    ].join(' · ');
  }

  Future<void> rematch() async {
    final round = widget.round;
    final bank = round.bank;
    if (bank is! RoomBank) return;
    final plan = bank.plan;
    final topics = <String, Set<String>>{};
    for (final q in report.questions) {
      if (q['subject_key'] is String && q['topic'] is String) {
        (topics[q['subject_key']] ??= {}).add(q['topic']);
      }
    }
    final essay = round.state?['essay'];
    final seed = <String, dynamic>{
      'visibility': round.state?['visibility'],
      'pace': round.state?['pace'],
      'count': report.questions.length.clamp(round.exam ? 5 : 1, 60),
      if (essay is Map) ...{
        'essay': essay['mode'],
        'writing': essay['minutes'],
      },
      if (topics.isNotEmpty)
        'selection': {for (final e in topics.entries) e.key: e.value.toList()},
      ...plan,
    };
    if (plan['selection'] == null) {
      inform(
        context,
        'A revanche usa os assuntos desta rodada. Confira a quantidade e o tempo antes de criar.',
      );
    }
    final id = await showScreen<String>(
      context,
      CreateScreen(round.api, bank.session, seed: seed),
    );
    if (mounted && id != null) {
      await showScreen<void>(context, RoundScreen(round.api, bank.session, id));
    }
  }

  void review() => showScreen<void>(
    context,
    Builder(
      builder: (context) {
        final desktop = socialDesktop(context);
        final questions = [for (final q in report.questions) correction(q)];
        return Scaffold(
          appBar: desktop ? null : AppBar(title: const Text('Rever questões')),
          body: desktop
              ? socialDesktopPage(context, 'Rever questões', questions, [])
              : page(questions),
        );
      },
    ),
  );
  Future<void> record() async {
    setState(() => busy = true);
    await widget.round.save(report.mistakes, rows(report.me['answers']));
    if (!mounted) return;
    setState(() => busy = false);
    inform(
      context,
      widget.round.warning ??
          'Erros registrados no caderno, sem repetir tentativas.',
    );
  }

  Widget correction(Json q) {
    final a = report.answer(report.me, q), correct = q['correct_choice'];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      title: Text("${q['position']} · ${q['topic']}"),
      subtitle: Text(
        "Você · ${letter(a?['choice'])} · Gabarito ${letter(correct)}",
      ),
      children: [
        stack([
          QuestionView(
            details: {
              'prompt': q['statement'],
              'passage': q['text'],
              'figure': q['figure'],
            },
          ),
          for (final (i, option) in (q['options'] as List).indexed)
            Text('${letter(i)} · $option${i == correct ? ' · Correta' : ''}'),
          Text("Acertos da turma · ${q['accuracy_pct']}%"),
          if (report.open)
            for (final p in report.ranking)
              Text("${p['name']} · ${letter(report.answer(p, q)?['choice'])}")
          else
            Text("Sem resposta · ${q['unanswered_count']}"),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = socialDesktop(context);
    if (report.cancelled) {
      return Scaffold(
        appBar: desktop ? null : AppBar(title: const Text('Resultado')),
        body: desktop
            ? socialDesktopPage(context, 'Resultado da sala', [
                notice('Sala cancelada'),
              ], [])
            : page([notice('Sala cancelada')]),
      );
    }
    final data = report.data,
        me = report.me,
        ranking = report.ranking,
        total = report.questions.length;
    final subjects = {
      for (final s in rows(data['subjects']))
        (
          label: s['subject_name'] as String,
          correct: report.hits(me, s),
          total: report.size(s),
        ): [
          if (s['accuracy_pct'] != null) "Turma ${s['accuracy_pct']}%",
          if (report.ahead(s) case final ahead when ahead.isNotEmpty) ahead,
        ].join(' · '),
    };
    final ended = ranking.where((p) => p['id'] == data['ended_by']).firstOrNull;
    final theme = Theme.of(context);
    final introduction = <Widget>[
      if (report.podium.isEmpty) notice(report.message) else Podium(report),
      if (ended != null) Text("Encerrada por ${displayName(ended)}"),
    ];
    final rankingPanel = panel([
      section(context, 'Ranking'),
      for (final (i, p) in ranking.indexed)
        desktopRankingEntry(
          desktop,
          i,
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: p['id'] == me['id']
                  ? theme.colorScheme.primaryContainer
                  : null,
            ),
            child: stack([
              if (desktop)
                Row(
                  children: [
                    if (p['rank'] <= 3)
                      CircleAvatar(
                        backgroundColor: podiumMetal(context, p['rank']).$1,
                        foregroundColor: podiumMetal(context, p['rank']).$3,
                        child: Text("${p['rank']}º"),
                      )
                    else
                      Text("${p['rank']}º"),
                    const SizedBox(width: 8),
                    RoomAvatar(p, radius: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "${displayName(p)}${p['id'] == me['id'] ? ' · Você' : ''} · ${p['correct']} acertos",
                      ),
                    ),
                  ],
                )
              else
                Text(
                  "${p['rank']}º · ${displayName(p)}${p['id'] == me['id'] ? ' · Você' : ''} · ${p['correct']} acertos",
                  style: theme.textTheme.titleMedium,
                ),
              if (report.open) Text(detail(p)),
            ]),
          ),
        ),
    ]);
    final actions = <Widget>[
      if (report.weak case final Json weak)
        button(
          "Treinar ${weak['subject_name']}",
          () => showScreen<void>(
            context,
            BankPracticeScreen(initialSubject: weak['subject_key']),
          ),
          primary: true,
        ),
      if (widget.round.bank is RoomBank) button('Revanche', rematch),
      button('Rever questões', review),
    ];
    final highlights = panel([
      section(context, 'Destaques'),
      for (final h in report.highlights) Text(h),
      for (final (key, label) in [
        ('easiest_subject', 'Mais acertos da turma'),
        ('hardest_subject', 'Desafio da turma'),
      ])
        if (data[key] case final Map s)
          Text("$label · ${s['subject_name']} (${s['accuracy_pct']}%)"),
    ]);
    final overview = panel([
      heading(context, Icons.landscape_outlined, 'Você nesta sala'),
      CountUp(me['correct'], suffix: ' de $total acertos'),
      SmoothProgress(
        total == 0 ? 0 : me['correct'] / total,
        label: 'Seus acertos',
      ),
      Text(detail(me, showGuesses: false)),
      if (subjects.isNotEmpty) ...[
        section(context, 'Por matéria'),
        SubjectReport(subjects.keys.toList(), details: subjects),
      ],
      section(context, 'Resumo'),
      AnswerSummary(
        wrong: report.mistakes.length,
        blank: report.review.length - report.mistakes.length,
        guessed: me['guesses'],
        guessedCorrect: me['correct_guesses'],
      ),
    ]);
    final reviewPanels = <Widget>[
      panel([
        section(context, 'Para revisar'),
        if (report.review.isEmpty)
          const Text('Você acertou todas as questões.'),
        if (report.mistakes.isNotEmpty)
          button(
            'Enviar ao caderno de erros',
            busy ? null : record,
            primary: true,
          ),
        if (report.review.length > report.mistakes.length)
          const Text('As questões em branco ficam só neste resultado.'),
        if (widget.round.warning != null) notice(widget.round.warning!),
        for (final q in report.review) correction(q),
      ]),
      panel([
        section(context, 'Acertos'),
        for (final q in report.questions.where(
          (q) => report.answer(me, q)?['correct'] == true,
        ))
          correction(q),
      ]),
    ];
    return Scaffold(
      appBar: desktop ? null : AppBar(title: const Text('Resultado')),
      body: Stack(
        children: [
          if (desktop)
            socialDesktopPage(
              context,
              'Resultado da sala',
              [...introduction, highlights, panel(actions)],
              [rankingPanel, overview],
              below: reviewPanels,
            )
          else
            page([
              ...introduction,
              rankingPanel,
              ...actions,
              highlights,
              overview,
              ...reviewPanels,
            ]),
          if (report.celebrate) const Positioned.fill(child: Confetti()),
        ],
      ),
    );
  }
}

Widget desktopRankingEntry(bool desktop, int order, Widget child) =>
    desktop ? RiseIn(order: order, child: child) : child;
