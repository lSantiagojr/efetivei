import '../../questions/ui/content_picker.dart';
import '../domain/draw.dart';
import '../../questions/domain/practice_queue.dart';

import 'package:material_ui/material_ui.dart';

import '../../catalog/data/catalog_asset.dart';
import '../../friends/domain/social.dart';
import '../../goal/ui/goal_scope.dart';
import '../../planner/data/local_planning.dart' show bankSubjects;
import 'controls.dart';
import '../../study/domain/session.dart';
import '../domain/room_bank.dart';

String paceName(String pace) => switch (pace) {
  'timed' => 'Tempo por questão',
  'host' => 'Anfitrião conduz',
  _ => 'Prova com tempo total',
};
String whenLabel(DateTime t) =>
    '${t.day}/${t.month}/${t.year} às ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

class CreateScreen extends StatefulWidget {
  const CreateScreen(this.api, this.session, {this.seed = const {}, super.key});
  final Json seed;
  final Social api;
  final Session session;
  @override
  State<CreateScreen> createState() => _CreateState();
}

class _CreateState extends State<CreateScreen> {
  String name = 'Sala de estudos', pace = 'exam', essay = 'none';
  bool anonymous = true, busy = false;
  int minutes = 30, count = 10, writing = 60;
  DateTime? start, due;
  final friends = <String>{};
  PracticeQueue? catalog;
  ContentSelection? selection;
  List<ContentItem> items = [];
  List<Json> drawn = [];
  bool customCount = false, customTime = false;
  int get minimum => pace == 'exam' ? 5 : 1;
  List<Json> get batch => drawn.take(count.clamp(0, 60)).toList();
  void redraw(ContentSelection value) {
    selection = value;
    final queue = catalog!;
    final pool = balancedDraw(
      queue.rows,
      value,
      (q) => (subject: q.subjectKey, topic: q.topic),
      widget.session.random,
    );
    drawn = RoomBank.encodeBatch(queue, pool.map((q) => q.id), 60);
  }

  Future<void> choose() async {
    final goals = context.getInheritedWidgetOfExactType<GoalScope>()?.notifier;
    final goal = goals?.goal;
    final goalSubjects = goal == null
        ? const <String>{}
        : bankSubjects(
            goal,
            await loadExamCatalog(),
            customNames: {
              for (final id in goal.levels.keys) id: goals!.subjectName(id),
            },
          ).values.expand((ids) => ids).toSet();
    if (!mounted) return;
    var current = selection!;
    final result = await showScreen<ContentSelection>(
      context,
      StatefulBuilder(
        builder: (c, update) {
          final desktop = socialDesktop(c);
          final clear = IconButton(
            tooltip: 'Limpar seleção',
            onPressed: () => update(() => current = ContentSelection()),
            icon: const Icon(Icons.deselect),
          );
          final picker = SafeArea(
            bottom: false,
            child: ContentPicker(
              items: items,
              selection: current,
              goalSubjects: goalSubjects,
              onChanged: (v) => update(() => current = v),
            ),
          );
          return Scaffold(
            appBar: desktop
                ? null
                : AppBar(title: const Text('Conteúdo'), actions: [clear]),
            body: desktop
                ? DesktopPage(
                    title: 'Conteúdo',
                    actions: socialDesktopActions(c, [clear]),
                    body: picker,
                  )
                : picker,
            bottomNavigationBar: SafeArea(
              child: button(
                'Usar seleção',
                () => Navigator.pop(c, current),
                primary: true,
              ),
            ),
          );
        },
      ),
    );
    if (mounted && result != null) setState(() => redraw(result));
  }

  late final source = RoomBank(widget.session, widget.api.user, '');
  List<Json>? contacts;
  String? error;
  @override
  void initState() {
    super.initState();
    final seed = widget.seed;
    name = seed['name'] ?? name;
    pace = seed['pace'] == 'host' ? 'host' : 'exam';
    anonymous = seed['visibility'] != 'open';
    count = seed['count'] ?? count;
    minutes = seed['minutes'] ?? minutes;
    essay = seed['essay'] ?? essay;
    writing = seed['writing'] ?? writing;
    customCount = ![10, 20, 30].contains(count);
    customTime = ![30, 40, 60].contains(minutes);
    load();
  }

  Future<void> load() async {
    try {
      final queue = await source.load();
      catalog = queue;
      items = [
        for (final q in queue.rows)
          (subject: q.subjectKey, label: q.subjectLabel, topic: q.topic),
      ];
      redraw(
        selection ??
            (widget.seed['selection'] != null
                ? ContentSelection.fromJson(widget.seed['selection'])
                : ContentSelection.all(queue.subjects.keys)),
      );
      if (mounted) setState(() {});
      contacts = (await widget.api.friends())
          .where((p) => p['status'] == 'accepted')
          .toList();
      error = null;
    } on SocialError catch (e) {
      error = e.message;
    }
    if (mounted) setState(() {});
  }

  Future<void> schedule(bool deadline) async {
    final now = widget.session.now();
    final day = await showDatePicker(
      context: context,
      firstDate: DateUtils.dateOnly(now),
      lastDate: now.add(const Duration(days: 730)),
      initialDate: deadline ? due ?? start : start ?? now,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
    );
    if (time == null || !mounted) return;
    final date = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() {
      if (deadline) {
        due = date;
      } else {
        start = date;
        due = null;
      }
    });
  }

  Future<void> create() async {
    final now = widget.session.now();
    if (name.trim().isEmpty) {
      inform(context, 'Dê um nome à sala.');
      return;
    }
    if (start != null && !start!.isAfter(now)) {
      inform(context, 'Escolha um encontro futuro.');
      return;
    }
    if (essay == 'early' &&
        (start == null ||
            due == null ||
            !due!.isAfter(now) ||
            !due!.isBefore(start!))) {
      inform(context, 'Defina o prazo entre agora e o encontro.');
      return;
    }
    if (!valid) return;
    final config = <String, dynamic>{
      'subjects': selection!.subjects.keys.toList(),
      'selection': selection!.toJson(),
      'count': count,
      'minutes': minutes,
      'pace': pace,
      'name': name.trim(),
      'essay': essay,
      'writing': writing,
      'visibility': anonymous ? 'anonymous' : 'open',
      'draw': [for (final q in batch) q['id']],
      'distribution': distribution(batch),
    };
    final invited = friends.toList();
    setState(() => busy = true);
    try {
      final room = await widget.api.send('create_room', {
        'name': name.trim(),
        'summary': roomSummary(batch, pace == 'exam' ? minutes : null),
        'starts_at': start?.toUtc().toIso8601String(),
        'visibility': anonymous ? 'anonymous' : 'open',
        'pace': pace,
        'seconds_per_question': null,
        'exam_minutes': pace == 'exam' ? minutes : null,
        'essay': essay,
        'essay_minutes': essay == 'none' ? null : writing,
        'essay_deadline': essay == 'early'
            ? due?.toUtc().toIso8601String()
            : null,
      });
      final id = room['id'] as String;
      RoomBank(widget.session, widget.api.user, id).remember(config);
      if (invited.isNotEmpty) {
        try {
          await widget.api.send('invite_to_room', {
            'room': id,
            'friends': invited,
          });
        } on SocialError catch (_) {
          if (mounted) {
            inform(
              context,
              'Sala criada. Convites não confirmados. Compartilhe o código.',
            );
          }
        }
      }
      if (mounted) Navigator.pop(context, id);
    } on SocialError catch (e) {
      if (mounted) inform(context, e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool get valid =>
      count >= minimum &&
      count <= 60 &&
      drawn.length >= count &&
      (pace != 'exam' || minutes > 0 && minutes <= 2147483647);
  String get summary =>
      '$count questões · ${pace == 'exam' ? '$minutes min' : 'sem relógio'}';
  Widget number(String label, int initial, ValueChanged<int> change) => stack([
    Text(label),
    Semantics(
      label: label,
      child: TextFormField(
        initialValue: '$initial',
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(border: OutlineInputBorder()),
        onChanged: (v) => change(int.tryParse(v) ?? 0),
      ),
    ),
  ]);
  Widget times(
    List<int> choices,
    int current,
    String suffix,
    ValueChanged<int> change,
  ) => Wrap(
    spacing: 8,
    children: [
      for (final n in choices)
        ChoiceChip(
          materialTapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          label: Text(suffix == 'min' && n == 60 ? '1 h' : '$n $suffix'.trim()),
          selected: n == current,
          onSelected: (_) => setState(() => change(n)),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final desktop = socialDesktop(context);
    final footer = MediaQuery.viewInsetsOf(context).bottom > 0 && !desktop
        ? null
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .17,
                    ),
                    child: SingleChildScrollView(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          count < minimum || count > 60
                              ? 'Escolha de $minimum a 60 questões.'
                              : pace == 'exam' &&
                                    (minutes <= 0 || minutes > 2147483647)
                              ? 'Informe a duração em minutos.'
                              : catalog == null
                              ? 'Buscando questões…'
                              : count > drawn.length
                              ? 'Há ${drawn.length} questões disponíveis. Ajuste a quantidade ou o conteúdo.'
                              : '$summary\n${distribution(batch)}',
                        ),
                      ),
                    ),
                  ),
                  if (catalog != null && count > drawn.length)
                    button(
                      drawn.length >= minimum
                          ? 'Usar ${drawn.length} questões'
                          : 'Ajustar conteúdo',
                      drawn.length >= minimum
                          ? () => setState(() {
                              count = drawn.length;
                              customCount = false;
                            })
                          : choose,
                    )
                  else
                    button(
                      busy ? 'Criando…' : 'Criar sala',
                      busy || !valid ? null : create,
                      primary: true,
                    ),
                ],
              ),
            ),
          );
    final nameField = TextFormField(
      initialValue: name,
      maxLength: 32,
      onChanged: (v) => setState(() => name = v),
      decoration: const InputDecoration(
        labelText: 'Nome da sala',
        border: OutlineInputBorder(),
      ),
    );
    final leading = <Widget>[
      if (desktop) nameField,
      section(context, 'O que vai cair na prova?'),
      if (catalog != null) ...[
        button('Escolher matérias e assuntos', choose),
        Text('${selection!.subjects.length} matérias selecionadas'),
        for (final entry in selection!.subjects.entries)
          if (entry.value != null)
            Text(
              '${catalog!.subjects[entry.key] ?? entry.key} · ${entry.value!.join(', ')}',
            ),
      ],
      section(context, 'Quantas questões?'),
      times([10, 20, 30], customCount ? 0 : count, '', (v) {
        count = v;
        customCount = false;
      }),
      button('Outra quantidade', () => setState(() => customCount = true)),
      if (customCount)
        number(
          'Questões ($minimum a 60)',
          count,
          (v) => setState(() => count = v),
        ),
      section(context, 'Modelo'),
      for (final model in ['exam', 'host'])
        pick(
          paceName(model),
          pace == model,
          () => setState(() => pace = model),
          hint: model == 'host'
              ? 'A turma avança junto, sem relógio.'
              : 'Cada pessoa usa o tempo como quiser.',
        ),
      if (pace == 'exam') ...[
        times([30, 40, 60], customTime ? 0 : minutes, 'min', (v) {
          minutes = v;
          customTime = false;
        }),
        button('Outro tempo', () => setState(() => customTime = true)),
        if (customTime)
          number(
            'Tempo total em minutos',
            minutes,
            (v) => setState(() => minutes = v),
          ),
      ],
      const SizedBox(height: 16),
    ];
    final visibility = <Widget>[
      if (!desktop) nameField,
      section(context, 'Visibilidade'),
      pick(
        'Anônima',
        anonymous,
        () => setState(() => anonymous = true),
        hint: 'A turma vê só os acertos de cada pessoa.',
      ),
      pick(
        'Normal',
        !anonymous,
        () => setState(() => anonymous = false),
        hint: 'Na correção, todos veem quem marcou cada opção.',
      ),
    ];
    final trailing = <Widget>[
      panel([
        section(context, 'Redação'),
        for (final item in const {
          'none': 'Sem redação',
          'live': 'Ao vivo',
          'early': 'Antecipada',
        }.entries)
          pick(
            item.value,
            essay == item.key,
            () => setState(() => essay = item.key),
          ),
        if (essay != 'none')
          times([30, 45, 60, 90], writing, 'min', (v) => writing = v),
      ]),
      panel([
        section(context, 'Encontro'),
        button(
          start == null ? 'Agendar encontro' : whenLabel(start!),
          () => schedule(false),
        ),
        if (start != null && essay != 'early')
          button('Retirar agendamento', () => setState(() => start = null)),
        if (essay == 'early')
          button(
            due == null ? 'Prazo da redação' : whenLabel(due!),
            () => schedule(true),
          ),
      ]),
      panel([
        section(context, 'Convidar amigos'),
        if (contacts?.isEmpty == true) const Text('Nenhum amigo adicionado.'),
        for (final p in contacts ?? <Json>[])
          pick(
            p['name'] ?? 'Estudante',
            friends.contains(p['id']),
            () => setState(() {
              if (!friends.remove(p['id'])) {
                if (friends.length >= 9) {
                  inform(context, 'A sala comporta você e mais 9 pessoas.');
                  return;
                }
                friends.add(p['id']);
              }
            }),
            multi: true,
          ),
        if (error != null) ...[
          notice(error!),
          button('Tentar novamente', load),
        ] else if (contacts == null)
          const LinearProgressIndicator(semanticsLabel: 'Carregando amigos'),
      ]),
    ];
    return Scaffold(
      appBar: desktop ? null : AppBar(title: const Text('Criar sala')),
      bottomNavigationBar: desktop ? null : footer,
      body: desktop
          ? socialDesktopPage(
              context,
              'Criar sala',
              [panel(leading), panel(visibility)],
              [
                ...trailing,
                if (footer != null) panel([footer]),
              ],
            )
          : page([...leading, ...visibility, ...trailing]),
    );
  }
}
