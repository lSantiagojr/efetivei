import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/smooth_progress.dart';
import '../../friends/domain/social.dart';
import '../../friends/ui/widgets/social_controls.dart';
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
  String detail(Json p) {
    final ms = p['finish_ms'] ?? p['average_ms'];
    String subject(dynamic s) => s is Map ? s['subject_name'] : '$s';
    return [
      "${p['answered']} respondidas",
      if (ms != null)
        "${p['finish_ms'] == null ? 'Média' : 'Prova'} ${formatClock((ms / 1000).round())}",
      "${p['guesses']} chutes (${p['correct_guesses']} certos)",
      "Sequência de ${p['longest_streak']}",
      if (p['best_subject'] != null)
        'Ponto forte · ${subject(p['best_subject'])}',
      if (p['weakest_subject'] != null)
        'Revisar · ${subject(p['weakest_subject'])}',
    ].join(' · ');
  }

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
    if (report.cancelled) {
      return Scaffold(
        appBar: AppBar(title: const Text('Resultado')),
        body: page([notice('Sala cancelada')]),
      );
    }
    final data = report.data,
        me = report.me,
        ranking = report.ranking,
        total = report.questions.length;
    final ended = ranking.where((p) => p['id'] == data['ended_by']).firstOrNull;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Resultado')),
      body: page([
        panel([
          heading(context, Icons.flag_outlined, 'Pódio'),
          for (final p in ranking.take(3))
            Text(
              "${p['rank']}º · ${p['name']} · ${p['correct']} acertos",
              style: theme.textTheme.titleMedium,
            ),
          if (ended != null) Text("Encerrada por ${ended['name']}"),
        ], color: theme.colorScheme.primaryContainer),
        panel([
          section(context, 'Ranking'),
          for (final p in ranking)
            stack([
              Text(
                "${p['rank']}º · ${p['name']} · ${p['correct']} acertos",
                style: theme.textTheme.titleMedium,
              ),
              if (report.open) Text(detail(p)),
            ]),
        ]),
        panel([
          section(context, 'Destaques'),
          for (final h in report.highlights) Text(h),
          for (final (key, label) in [
            ('easiest_subject', 'Mais acertos da turma'),
            ('hardest_subject', 'Desafio da turma'),
          ])
            if (data[key] case final Map s)
              Text("$label · ${s['subject_name']} (${s['accuracy_pct']}%)"),
        ]),
        panel([
          heading(context, Icons.landscape_outlined, 'Você nesta sala'),
          Text(
            "${me['correct']} de $total acertos",
            style: theme.textTheme.headlineSmall,
          ),
          SmoothProgress(
            total == 0 ? 0 : me['correct'] / total,
            label: 'Seus acertos',
          ),
          Text(detail(me)),
          for (final s in rows(data['subjects']))
            stack([
              Text(s['subject_name'], style: theme.textTheme.titleMedium),
              Text(report.comparison(s)),
            ]),
        ]),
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
      ]),
    );
  }
}
