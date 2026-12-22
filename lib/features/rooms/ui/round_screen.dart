import '../../../app/widgets/app_dialog.dart';
import '../../../app/layout/breakpoints.dart';

import 'dart:async';

import '../../../app/widgets/rise_in.dart';
import '../../questions/ui/question_map.dart';
import '../../questions/ui/widgets/guess_chip.dart';
import '../../questions/domain/question_round.dart';
import 'avatar.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/option_tile.dart';
import '../../../app/widgets/smooth_progress.dart';
import '../../friends/domain/social.dart';
import 'controls.dart';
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
import 'room_summary.dart';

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
  QuestionRound? examRound;
  int get index => examRound?.index ?? 0;
  void syncExam() {
    if (!round.exam ||
        round.questions.isEmpty ||
        round.state?['phase'] != 'exam') {
      return;
    }
    examRound ??= QuestionRound(
      questions: [
        for (final q in round.questions)
          (
            id: q['id'],
            subject: q['subject_key'] ?? '',
            subjectLabel: q['subject_name'],
            topic: q['topic'] ?? '',
            details: q,
          ),
      ],
      mode: CorrectionMode.atEnd,
      newAttemptId: () => '',
    );
    for (final entry in examRound!.entries) {
      final pos = entry.question.details['position'];
      final a =
          round.pending[pos] ??
          round.answers.where((x) => x['position'] == pos).firstOrNull;
      entry.choice = a?['choice']?.toString();
    }
  }

  void visit(int destination) => setState(() => examRound!.visit(destination));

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
    round.onChanged = () => setState(syncExam);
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

  Widget members() {
    final people = round.people;
    final asking = round.state?['phase'] == 'question';
    final answered = people.where((p) => p['answered'] == true).length;
    final count = Text('$answered de ${people.length} já responderam');
    if (asking && !round.open) return panel([count]);
    return panel([
      heading(
        context,
        Icons.groups_outlined,
        socialDesktop(context) && round.state?['phase'] == 'lobby'
            ? 'Sala de espera'
            : 'Participantes',
      ),
      if (asking && round.host) count,
      for (final (i, p) in people.indexed)
        RiseIn(
          key: ValueKey(p['id']),
          order: i,
          child: Row(
            children: [
              RoomAvatar(p),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  [
                    p['name'] ?? 'Estudante',
                    if (p['id'] == round.state!['host']) 'anfitrião',
                    p['present'] == true ? 'presente' : 'ausente',
                    if (p['submitted'] == true)
                      'entregou'
                    else if (round.submitted)
                      'ainda não entregou'
                    else if (round.open && p['answered_count'] != null)
                      '${p['answered_count']} respostas'
                    else if (round.open && p['answered'] != null)
                      p['answered'] == true
                          ? 'respondeu'
                          : 'aguardando resposta',
                  ].join(' · '),
                ),
              ),
            ],
          ),
        ),
    ]);
  }

  Widget essay(Json e) {
    final live = e['mode'] == 'live', theme = e['theme'];
    final end = DateTime.tryParse(e[live ? 'ends_at' : 'deadline'] ?? '');
    final start = DateTime.tryParse(e['started_at'] ?? '');
    return panel([
      section(context, live ? 'Redação ao vivo' : 'Redação antecipada'),
      Text(
        '${e['minutes']} min · ${isDesktop(context) ? 'Redação' : 'Foto'} só neste aparelho',
      ),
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
            minutes: e['minutes'],
            deadline: live ? null : end?.add(offset),
            id: widget.id,
            profile: widget.api.user,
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
      final confirmed = await showAppDialog<bool>(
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

  List<Widget> lobby(Json data, {bool desktop = false}) {
    final plan = round.bank.plan;
    final count = plan['count'] as int?;
    return [
      panel([
        heading(context, Icons.flag_outlined, 'Código da sala'),
        SelectableText(
          data['code'],
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (data['summary'] case final Json summary)
          RoomSummary(summary)
        else if (plan['distribution'] != null) ...[
          Text(plan['distribution']),
          if (plan['selection'] case final Map selection)
            for (final topics in selection.values)
              if (topics is List) Text(topics.join(' · ')),
          if (round.exam) Text("${plan['minutes']} min para a prova toda"),
        ] else
          Text(data['name'] ?? 'Sala'),
        if (data['summary'] == null && round.hostPaced)
          const Text('Sem relógio'),
        const Text('Convide a turma com este código.'),
        button('Copiar código', () => copyCode(context, data['code'])),
        Text(
          '${paceName(data['pace'])} · ${round.open ? 'Normal' : 'Anônima'}',
        ),
        if (data['starts_at'] != null)
          Text(whenLabel(DateTime.parse(data['starts_at']).toLocal())),
      ], color: Theme.of(context).colorScheme.primaryContainer),
      if (!desktop) members(),
      if (round.host) ...[
        if (!round.needsPlan)
          button(
            round.exam ? 'Iniciar prova · $count questões' : 'Iniciar rodada',
            round.busy
                ? null
                : () => round.supply(round.exam || round.fixed ? count! : 12),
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

  QuestionMap questionMap(ValueChanged<int> select) => QuestionMap(
    currentIndex: index,
    states: [
      for (final entry in examRound!.entries)
        entry.marked
            ? socialDesktop(context) && entry.choice != null
                  ? QuestionMapState.reviewAnswered
                  : QuestionMapState.review
            : entry.choice != null
            ? QuestionMapState.answered
            : entry.skipped
            ? QuestionMapState.skipped
            : QuestionMapState.unseen,
    ],
    onSelect: select,
  );

  Future<void> grid() async {
    final selected = await showAppBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => questionMap((i) => Navigator.pop(c, i)),
    );
    if (mounted && selected != null) visit(selected);
  }

  Future<void> submit() async {
    final open = examRound!.open;
    final send = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Entregar prova?'),
        content: Text(
          open.isEmpty
              ? 'Depois de entregar, não dá para trocar as respostas.'
              : '${open.length} em aberto. Vão ficar em branco se você entregar agora.',
        ),
        actions: [
          button(
            open.isEmpty ? 'Voltar' : 'Ir à primeira em aberto',
            () => Navigator.pop(c, false),
          ),
          button('Entregar', () => Navigator.pop(c, true), primary: true),
        ],
      ),
    );
    if (!mounted) return;
    if (send == false && open.isNotEmpty) visit(open.first);
    if (send == true && !await round.act('submit_exam') && mounted) {
      final message = round.offline
          ? 'Sem rede. Reconecte para entregar a prova.'
          : round.pending.isNotEmpty
          ? 'Aguarde o envio das respostas e tente entregar de novo.'
          : 'Não consegui entregar a prova. Tente novamente.';
      inform(context, message);
    }
  }

  Widget navigation() {
    final model = examRound!;
    final last = index + 1 == model.entries.length;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QuestionNavigationBar(
              onPrevious: index == 0 ? null : () => visit(index - 1),
              onNext: last ? null : () => visit(index + 1),
              nextLabel: !last && model.current.choice == null
                  ? 'Pular'
                  : 'Próxima',
            ),
            const SizedBox(height: 8),
            button(
              'Finalizar prova',
              round.pending.isEmpty && !round.busy && !round.offline
                  ? submit
                  : null,
              primary: true,
            ),
            if (round.offline || round.pending.isNotEmpty)
              Semantics(
                liveRegion: true,
                child: Text(
                  round.offline
                      ? 'Sem rede · ${round.pending.length} pendentes. Tentando de novo…'
                      : '${round.pending.length} pendentes…',
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> play(Json data, {bool desktop = false, List<Widget>? sidebar}) {
    final exam = round.exam, qs = round.questions;
    if (exam && round.submitted) {
      return [
        notice('Prova entregue. Aguardando a turma.'),
        if (!desktop) members(),
        if (round.host)
          button(
            'Encerrar sala',
            () => leave(
              'end_room',
              'Encerrar sala',
              'A rodada termina para todos.',
            ),
          ),
      ];
    }
    if (qs.isEmpty) return [notice('Buscando questão…')];
    final q = exam
        ? qs[index]
        : qs.firstWhere(
            (q) => q['position'] == data['position'],
            orElse: () => qs.last,
          );
    final pos = q['position'] as int, reveal = data['phase'] == 'reveal';
    final a =
        round.pending[pos] ??
        round.answers.where((a) => a['position'] == pos).firstOrNull;
    final fixedAnswer = !exam && !round.hostPaced && a != null;
    final choice = reveal || round.submitted || fixedAnswer
            ? (a?['choice'])
            : (picks[pos] ?? a?['choice']),
        guessed = guesses[pos] ?? a?['guessed'] ?? false;
    final locked =
        reveal ||
        round.submitted ||
        fixedAnswer ||
        round.busy ||
        !exam && round.offline ||
        round.left == 0;
    final options = List<String>.from(q['options']);
    final version = data['version'] as int;
    final question = <Widget>[
      if (!exam)
        Text(
          round.open
              ? 'Normal · Respostas na correção'
              : 'Anônima · Só totais da turma',
        ),
      if (exam && !desktop) button('Mapa de questões', grid),
      section(context, exam ? 'Questão $pos de ${qs.length}' : 'Questão $pos'),
      if (!exam && round.left != null)
        Text(
          '${reveal ? 'Próxima em' : 'Tempo restante'} · ${formatClock(round.left!)}',
        ),
      if (exam) ...[
        Text(
          '${(qs.length - examRound!.open.length)} de ${qs.length} respondidas',
        ),
        SmoothProgress(
          (qs.length - examRound!.open.length) / qs.length,
          label: 'Prova respondida',
        ),
      ],
      const SizedBox(height: 12),
      RiseIn(
        key: ValueKey(pos),
        child: Text('${q['subject_name']} · ${q['topic']}'),
      ),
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
            onTap: locked
                ? null
                : () {
                    if (exam) {
                      round.queue(pos, i, guessed);
                    } else {
                      setState(() => picks[pos] = i);
                    }
                  },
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
                : 'Reveja esta questão',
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
      else if (fixedAnswer)
        notice(
          a['guessed'] == true
              ? 'Resposta enviada · Chute'
              : 'Resposta enviada',
        )
      else ...[
        GuessChip(
          value: guessed,
          onToggle: locked
              ? null
              : () {
                  setState(() => guesses[pos] = !guessed);
                  if (exam && choice != null) {
                    round.queue(pos, choice, !guessed);
                  }
                },
        ),
        if (exam) ...[
          if (a != null)
            notice(
              round.pending.containsKey(pos)
                  ? 'Resposta pendente'
                  : 'Resposta salva. Dá para trocar até entregar.',
            ),
        ] else ...[
          if (round.hostPaced)
            notice(
              a == null
                  ? 'Dá para trocar até o anfitrião fechar a questão.'
                  : 'Resposta salva. Você ainda pode trocar.',
            ),
          button(
            a == null ? 'Enviar resposta' : 'Atualizar resposta',
            locked ||
                    choice == null ||
                    a != null &&
                        a['choice'] == choice &&
                        a['guessed'] == guessed
                ? null
                : () async {
                    if (await round.answer(pos, choice, guessed) && mounted) {
                      if (round.hostPaced && a != null) {
                        inform(context, 'Resposta trocada');
                      }
                      setState(() {
                        picks.remove(pos);
                        guesses.remove(pos);
                      });
                    }
                  },
            primary: true,
          ),
        ],
      ],
      if (!exam && !desktop) ...[const SizedBox(height: 16), members()],
    ];
    final controls = <Widget>[
      if (data['pace'] == 'host' &&
          reveal &&
          round.host &&
          data['queued_questions'] == 0 &&
          round.fixed)
        button(
          'Concluir rodada',
          round.busy ? null : () => round.act('end_room'),
          primary: true,
        )
      else if (data['pace'] == 'host')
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
      if ((!exam || round.host) && round.pending.isEmpty)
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
    if (sidebar != null) {
      sidebar.addAll(controls);
      return question;
    }
    return [...question, ...controls];
  }

  @override
  Widget build(BuildContext context) {
    final data = round.state;
    if (round.result != null) return ResultScreen(round);
    final playing =
        data?['phase'] == 'exam' && !round.submitted && examRound != null;
    final desktop = socialDesktop(context);
    final toolbar = playing
        ? [
            IconButton(
              tooltip: examRound!.current.marked
                  ? 'Retirar marca de revisão'
                  : 'Marcar para revisar',
              onPressed: () => setState(() {
                final entry = examRound!.current;
                entry.marked = !entry.marked;
              }),
              icon: Icon(
                examRound!.current.marked ? Icons.flag : Icons.flag_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Mapa de questões',
              onPressed: grid,
              icon: const Icon(Icons.grid_view),
            ),
            IconButton(
              tooltip: 'Entregar prova',
              onPressed: round.busy || round.offline || round.pending.isNotEmpty
                  ? null
                  : submit,
              icon: const Icon(Icons.done_all),
            ),
          ]
        : <Widget>[];
    final appTitle = playing
        ? Semantics(
            label: 'Tempo restante da prova',
            child: FittedBox(
              child: Text(
                formatClock(round.left ?? 0),
                style: desktop
                    ? Theme.of(context).textTheme.headlineSmall
                    : null,
              ),
            ),
          )
        : Text(data?['name'] ?? 'Sala', overflow: TextOverflow.ellipsis);
    final footer = playing
        ? navigation()
        : round.offline
        ? SafeArea(
            child: Semantics(
              liveRegion: true,
              child: button(
                'Sem rede · Reconectando…',
                () => round.refresh(heartbeat: true),
              ),
            ),
          )
        : null;
    final sidebar = <Widget>[];
    final leaveButton = button(
      'Sair da sala',
      round.busy || round.pending.isNotEmpty
          ? null
          : () => leave(
              'leave_room',
              'Sair da sala',
              round.host
                  ? 'Outra pessoa presente poderá assumir a sala.'
                  : 'Você deixará a rodada.',
            ),
    );
    final content = <Widget>[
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
        if (data['phase'] == 'lobby')
          ...lobby(data, desktop: desktop)
        else
          ...play(data, desktop: desktop, sidebar: desktop ? sidebar : null),
        if (!desktop) ...[const SizedBox(height: 16), leaveButton],
      ],
    ];
    return Scaffold(
      appBar: desktop ? null : AppBar(actions: toolbar, title: appTitle),
      bottomNavigationBar: footer,
      body: desktop
          ? socialDesktopPage(
              context,
              data?['name'] ?? 'Sala',
              data?['phase'] == 'lobby' ? content : [panel(content)],
              [
                if (playing) panel([appTitle, questionMap(visit)]),
                if (sidebar.isNotEmpty) panel(sidebar),
                if (data != null && data['phase'] != 'done') members(),
                if (data != null && data['phase'] != 'done') leaveButton,
              ],
              actions: toolbar,
              independentScroll: true,
              leadingKey: ValueKey((data?['phase'], data?['position'], index)),
            )
          : page(
              key: ValueKey((data?['phase'], data?['position'], index)),
              content,
            ),
    );
  }
}
