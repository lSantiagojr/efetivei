import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/option_tile.dart';
import '../../../app/widgets/smooth_progress.dart';
import '../../friends/domain/social.dart';
import '../../friends/ui/widgets/social_controls.dart';
import '../../mock/ui/mock_format.dart';
import '../../mock/ui/widgets/exam_text.dart';
import '../../mock/ui/widgets/question_view.dart';
import '../../study/domain/session.dart';
import '../../study/ui/screens.dart' show drawRoomTheme, roomEssayView;
import '../domain/report.dart';
import '../domain/room_bank.dart';
import '../domain/round_controller.dart';
import 'create_screen.dart';
import 'result_screen.dart';

class RoundScreen extends StatefulWidget {
  const RoundScreen(this.api, this.session, this.id, {super.key});
  final Social api;
  final Session session;
  final String id;
  @override
  State<RoundScreen> createState() => _RoundState();
}

class _RoundState extends State<RoundScreen> {
  late final bank = RoomBank(widget.session, widget.api.user, widget.id);
  late final round = RoundController(widget.api, bank, widget.session.now);
  int index = 0;
  final picks = <int, int>{}, guesses = <int, bool>{};
  Room? paper;
  StreamSubscription<String?>? auth;
  @override
  void initState() {
    super.initState();
    auth = widget.api.server.changes.listen((user) {
      if (mounted && user != widget.api.user) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
    round.onChanged = () => setState(() {});
    round.start();
  }

  @override
  void dispose() {
    auth?.cancel();
    round.dispose();
    super.dispose();
  }

  Future<void> leave(String rpc, String title, String hint) async {
    if (!await confirm(context, '$title?', hint, title) || !mounted) return;
    if (await round.act(rpc) &&
        mounted &&
        (rpc == 'leave_room' || rpc == 'close_room')) {
      Navigator.pop(context);
    }
  }

  Widget members() => panel([
    heading(context, Icons.groups_outlined, 'Participantes'),
    for (final p in round.people)
      Text(
        [
          p['name'] ?? 'Estudante',
          if (p['id'] == round.state!['host']) 'anfitrião',
          p['present'] == true ? 'presente' : 'ausente',
          if (p['submitted'] == true)
            'entregou'
          else if (p['answered_count'] != null)
            '${p['answered_count']} respostas'
          else if (p['answered'] != null)
            p['answered'] == true ? 'respondeu' : 'aguardando resposta',
        ].join(' · '),
      ),
  ]);
  Widget essay(Json e) {
    final live = e['mode'] == 'live', theme = e['theme'];
    final end = DateTime.tryParse(e[live ? 'ends_at' : 'deadline'] ?? '');
    final start = DateTime.tryParse(e['started_at'] ?? '');
    return panel([
      section(context, live ? 'Redação ao vivo' : 'Redação antecipada'),
      Text('${e['minutes']} min · Foto só neste aparelho'),
      if (end != null) Text('Até ${whenLabel(end.toLocal())}'),
      if (theme == null && round.host)
        button(
          'Revelar tema',
          round.busy
              ? null
              : () async {
                  if (await confirm(
                        context,
                        'Revelar tema?',
                        live
                            ? 'O tempo começa para todos.'
                            : 'Todos poderão iniciar a redação.',
                        'Revelar',
                      ) &&
                      mounted) {
                    await round.act('start_essay', {
                      'theme': drawRoomTheme(widget.session),
                    });
                  }
                },
        )
      else if (theme == null)
        const Text('Aguardando o anfitrião')
      else ...[
        Text(theme),
        button('Abrir redação', () async {
          if (!live &&
              bank.essayStart == null &&
              !await confirm(
                context,
                'Iniciar redação?',
                'Seu tempo começa agora.',
                'Iniciar',
              )) {
            return;
          }
          if (!mounted) return;
          final started = live
              ? start ?? round.now
              : await bank.beginEssay(round.now);
          if (!mounted) return;
          final offset = widget.session.now().difference(round.now);
          paper ??= Room(
            round.state!['name'],
            widget.session.now(),
            code: round.state!['code'],
            mode: live ? 1 : 2,
            online: true,
            minutes: e['minutes'],
            deadline: live ? null : end?.add(offset),
          );
          final view = roomEssayView(paper!, theme, started.add(offset));
          if (view != null) {
            await showScreen<void>(context, view);
          } else if (mounted) {
            inform(context, 'Tema indisponível neste banco.');
          }
        }),
      ],
    ]);
  }

  Future<void> chooseSubjects() async {
    try {
      final catalog = (await bank.load()).subjects;
      if (!mounted || !round.needsPlan) return;
      final selected = <String>{};
      final exam = round.exam;
      int? count;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(
          builder: (c, update) => AlertDialog(
            scrollable: true,
            title: const Text('Matérias da sala'),
            content: stack([
              if (exam) ...[
                const Text('Quantidade de questões (5 a 60)'),
                TextField(
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Questões',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => update(() => count = int.tryParse(v)),
                ),
              ],
              pick(
                'Todas as matérias',
                selected.isEmpty,
                () => update(selected.clear),
              ),
              for (final entry in catalog.entries)
                pick(
                  entry.value,
                  selected.contains(entry.key),
                  () => update(() {
                    if (!selected.add(entry.key)) selected.remove(entry.key);
                  }),
                  multi: true,
                ),
            ]),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Voltar'),
              ),
              button(
                'Confirmar',
                exam && ((count ?? 0) < 5 || count! > 60)
                    ? null
                    : () => Navigator.pop(c, true),
                primary: true,
              ),
            ],
          ),
        ),
      );
      if (mounted && confirmed == true) {
        await round.configure(selected.toList(), count: count);
      }
    } on SocialError catch (e) {
      if (mounted) inform(context, e.message);
    }
  }

  List<Widget> lobby(Json data) {
    final plan = round.bank.plan;
    final count = plan['count'] as int?;
    return [
      panel([
        heading(context, Icons.flag_outlined, 'Código da sala'),
        SelectableText(
          data['code'],
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        button('Copiar código', () => copyCode(context, data['code'])),
        Text(
          '${paceName(data['pace'])} · ${round.open ? 'Normal' : 'Anônima'}',
        ),
        if (data['starts_at'] != null)
          Text(whenLabel(DateTime.parse(data['starts_at']).toLocal())),
      ], color: Theme.of(context).colorScheme.primaryContainer),
      members(),
      if (round.host) ...[
        if (!round.needsPlan)
          button(
            round.exam ? 'Iniciar prova · $count questões' : 'Iniciar rodada',
            round.busy ? null : () => round.supply(round.exam ? count! : 12),
            primary: true,
          ),
        button(
          'Cancelar sala',
          round.busy
              ? null
              : () => leave(
                  'close_room',
                  'Cancelar sala',
                  'A sala será fechada para todos.',
                ),
        ),
      ] else
        notice('Aguardando o anfitrião'),
    ];
  }

  Future<void> grid() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            section(c, 'Questões'),
            const Text('✓ Respondida · ? Chute · □ Em branco'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, q) in round.questions.indexed)
                  gridTile(c, i, q['position']),
              ],
            ),
          ],
        ),
      ),
    );
    if (mounted && selected != null) setState(() => index = selected);
  }

  Widget gridTile(BuildContext c, int i, int pos) {
    final a = round.answers.where((a) => a['position'] == pos).firstOrNull;
    final (icon, status) = a == null
        ? (Icons.crop_square, 'em branco')
        : a['guessed'] == true
        ? (Icons.help_outline, 'chute')
        : (Icons.check, 'respondida');
    return Semantics(
      label: 'Questão $pos, $status',
      selected: index == i,
      child: OutlinedButton(
        onPressed: () => Navigator.pop(c, i),
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [Text('$pos'), Icon(icon)],
        ),
      ),
    );
  }

  List<Widget> play(Json data) {
    final exam = round.exam, qs = round.questions;
    if (qs.isEmpty) return [notice('Buscando questão…')];
    final q = exam
        ? qs[index]
        : qs.firstWhere(
            (q) => q['position'] == data['position'],
            orElse: () => qs.last,
          );
    final pos = q['position'] as int, reveal = data['phase'] == 'reveal';
    final a = round.answers.where((a) => a['position'] == pos).firstOrNull;
    final choice = reveal || round.submitted || !exam && a != null
            ? (a?['choice'])
            : (picks[pos] ?? a?['choice']),
        guessed = guesses[pos] ?? a?['guessed'] ?? false;
    final locked =
        reveal ||
        round.submitted ||
        !exam && a != null ||
        round.busy ||
        round.offline ||
        round.left == 0;
    final options = List<String>.from(q['options']);
    final version = data['version'] as int;
    return [
      if (!exam)
        Text(
          round.open
              ? 'Normal · Respostas na correção'
              : 'Anônima · Só totais da turma',
        ),
      if (exam) button('Mapa de questões', grid),
      section(context, exam ? 'Questão $pos de ${qs.length}' : 'Questão $pos'),
      if (round.left != null)
        Text(
          '${reveal ? 'Próxima em' : 'Tempo restante'} · ${formatClock(round.left!)}',
        ),
      if (exam) ...[
        Text('${round.answers.length} de ${qs.length} respondidas'),
        SmoothProgress(
          round.answers.length / qs.length,
          label: 'Prova respondida',
        ),
      ],
      const SizedBox(height: 12),
      Text('${q['subject_name']} · ${q['topic']}'),
      QuestionView(
        details: {
          'prompt': q['statement'],
          'passage': q['text'],
          'figure': q['figure'],
        },
      ),
      const SizedBox(height: 16),
      for (final (i, text) in options.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OptionTile(
            leading: Text(letter(i)),
            state: reveal && q['correct_choice'] == i
                ? OptionState.correct
                : choice == i
                ? reveal
                      ? OptionState.incorrect
                      : OptionState.selected
                : OptionState.neutral,
            onTap: locked ? null : () => setState(() => picks[pos] = i),
            child: ExamText(text),
          ),
        ),
      if (reveal) ...[
        panel([
          section(context, 'Gabarito · ${letter(q['correct_choice'])}'),
          Text(
            a == null
                ? 'Você não marcou'
                : a['choice'] == q['correct_choice']
                ? 'Você acertou'
                : 'Você errou',
          ),
          if (round.open)
            for (final p in rows(
              data['revealed_answers'],
            ).where((p) => p['position'] == pos))
              Text("${p['name']} · ${letter(p['choice'])}")
          else
            Text("Sem resposta · ${q['unanswered_count']}"),
        ]),
      ] else if (round.submitted)
        notice('Prova entregue. Aguardando a correção.')
      else if (!exam && a != null)
        notice(
          a['guessed'] == true
              ? 'Resposta enviada · Chute'
              : 'Resposta enviada',
        )
      else ...[
        pick(
          'Chutei',
          guessed,
          locked ? null : () => setState(() => guesses[pos] = !guessed),
          multi: true,
        ),
        button(
          a == null ? 'Confirmar resposta' : 'Atualizar resposta',
          locked ||
                  choice == null ||
                  a != null && a['choice'] == choice && a['guessed'] == guessed
              ? null
              : () async {
                  if (await round.answer(pos, choice, guessed) && mounted) {
                    setState(() {
                      picks.remove(pos);
                      guesses.remove(pos);
                    });
                  }
                },
          primary: true,
        ),
      ],
      if (exam) ...[
        Wrap(
          spacing: 8,
          children: [
            button(
              'Anterior',
              index == 0 ? null : () => setState(() => index--),
            ),
            button(
              'Próxima',
              index + 1 >= qs.length ? null : () => setState(() => index++),
            ),
          ],
        ),
        if (!round.submitted)
          button(
            'Entregar prova',
            round.busy
                ? null
                : () => leave(
                    'submit_exam',
                    'Entregar prova',
                    '${round.answers.length} de ${qs.length} respostas confirmadas. As demais contarão como erro. Você não poderá alterar a prova.',
                  ),
          ),
      ],
      const SizedBox(height: 16),
      members(),
      if (data['pace'] == 'host')
        if (!round.host)
          notice('Aguardando o anfitrião')
        else
          button(
            reveal ? 'Próxima questão' : 'Fechar questão',
            round.busy
                ? null
                : () async {
                    if (await confirm(
                          context,
                          reveal ? 'Seguir para a próxima?' : 'Fechar questão?',
                          reveal
                              ? 'A turma avançará junto.'
                              : 'Quem não marcou ficará sem resposta.',
                          'Confirmar',
                        ) &&
                        mounted) {
                      await round.advance(version);
                    }
                  },
            primary: reveal || a != null,
          ),
      if (!exam || round.host)
        button(
          'Encerrar sala',
          round.busy
              ? null
              : () => leave(
                  'end_room',
                  'Encerrar sala',
                  'A rodada termina para todos.',
                ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final data = round.state;
    if (round.result != null) return ResultScreen(round);
    return Scaffold(
      appBar: AppBar(
        title: Text(data?['name'] ?? 'Sala', overflow: TextOverflow.ellipsis),
      ),
      bottomNavigationBar: round.offline
          ? SafeArea(
              child: Semantics(
                liveRegion: true,
                child: button(
                  'Sem rede · Reconectando…',
                  () => round.refresh(heartbeat: true),
                ),
              ),
            )
          : null,
      body: page(key: ValueKey((data?['phase'], data?['position'], index)), [
        if (round.error != null && !round.offline) ...[
          notice(round.error!),
          button('Tentar novamente', () => round.refresh()),
        ],
        if (round.warning != null) notice(round.warning!),
        if (data == null && round.error == null || data?['phase'] == 'done')
          const LinearProgressIndicator(semanticsLabel: 'Carregando sala'),
        if (data != null && data['phase'] != 'done') ...[
          if (round.needsPlan)
            panel([
              notice(
                'Você é o anfitrião. Escolha as matérias para enviar novas questões.',
              ),
              button(
                'Escolher matérias',
                round.busy ? null : chooseSubjects,
                primary: data['phase'] == 'lobby',
              ),
            ]),
          if (data['essay'] case final Map<String, dynamic> e
              when e['mode'] != 'none')
            essay(e),
          if (data['phase'] == 'lobby') ...lobby(data) else ...play(data),
          const SizedBox(height: 16),
          button(
            'Sair da sala',
            round.busy
                ? null
                : () => leave(
                    'leave_room',
                    'Sair da sala',
                    round.host
                        ? 'Outra pessoa presente poderá assumir a sala.'
                        : 'Você deixará a rodada.',
                  ),
          ),
        ],
      ]),
    );
  }
}
