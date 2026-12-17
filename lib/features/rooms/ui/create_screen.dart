import 'package:material_ui/material_ui.dart';

import '../../friends/domain/social.dart';
import '../../friends/ui/widgets/social_controls.dart';
import '../../study/domain/session.dart';
import '../domain/room_bank.dart';

String paceName(String pace) => switch (pace) {
  'timed' => 'Tempo por questão',
  'host' => 'Anfitrião avança',
  _ => 'Simulado',
};
String whenLabel(DateTime t) =>
    '${t.day}/${t.month}/${t.year} às ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

class CreateScreen extends StatefulWidget {
  const CreateScreen(this.api, this.session, {super.key});
  final Social api;
  final Session session;
  @override
  State<CreateScreen> createState() => _CreateState();
}

class _CreateState extends State<CreateScreen> {
  String name = '', pace = 'timed', essay = 'none';
  bool anonymous = true, busy = false;
  int seconds = 60, minutes = 60, count = 10, writing = 60;
  DateTime? start, due;
  final subjects = <String>{}, friends = <String>{};
  Map<String, String>? catalog;
  late final source = RoomBank(widget.session, widget.api.user, '');
  List<Json>? contacts;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      catalog = (await source.load()).subjects;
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
    if (pace == 'exam' && (count < 5 || count > 60 || minutes <= 0)) {
      inform(context, 'Use de 5 a 60 questões e informe a duração.');
      return;
    }
    setState(() => busy = true);
    try {
      final available = (await source.load()).rows
          .where((q) => subjects.isEmpty || subjects.contains(q.subjectKey))
          .length;
      if (!mounted) return;
      if (available < (pace == 'exam' ? count : 1)) {
        inform(
          context,
          'Há $available questões nessa seleção. Inclua mais matérias.',
        );
        return;
      }
      final room = await widget.api.send('create_room', {
        'name': name.trim(),
        'starts_at': start?.toUtc().toIso8601String(),
        'visibility': anonymous ? 'anonymous' : 'open',
        'pace': pace,
        'seconds_per_question': pace == 'timed' ? seconds : null,
        'exam_minutes': pace == 'exam' ? minutes : null,
        'essay': essay,
        'essay_minutes': essay == 'none' ? null : writing,
        'essay_deadline': essay == 'early'
            ? due?.toUtc().toIso8601String()
            : null,
      });
      final id = room['id'] as String;
      RoomBank(
        widget.session,
        widget.api.user,
        id,
      ).remember({'subjects': subjects.toList(), 'count': count});
      if (friends.isNotEmpty) {
        try {
          await widget.api.send('invite_to_room', {
            'room': id,
            'friends': friends.toList(),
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
          label: Text('$n $suffix'),
          selected: n == current,
          onSelected: (_) => setState(() => change(n)),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Criar sala')),
    body: page([
      TextFormField(
        initialValue: name,
        maxLength: 32,
        onChanged: (v) => name = v,
        decoration: const InputDecoration(
          labelText: 'Nome da sala',
          border: OutlineInputBorder(),
        ),
      ),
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
      section(context, 'Avanço'),
      for (final entry in const {
        'timed': 'Fecha no prazo ou quando todos respondem.',
        'host': 'O anfitrião confirma a correção e a próxima questão.',
        'exam': 'Um prazo para a prova toda. Revise antes de entregar.',
      }.entries)
        pick(
          paceName(entry.key),
          pace == entry.key,
          () => setState(() => pace = entry.key),
          hint: entry.value,
        ),
      if (pace == 'timed')
        times([30, 60, 90], seconds, 's', (v) => seconds = v),
      if (pace == 'exam')
        panel([
          number('Tempo da prova em minutos', minutes, (v) => minutes = v),
          number('Questões (5 a 60)', count, (v) => count = v),
        ]),
      const SizedBox(height: 12),
      panel([
        section(context, 'Matérias'),
        Text(
          subjects.isEmpty
              ? 'Todas as matérias'
              : '${subjects.length} selecionadas',
        ),
        if (catalog != null)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Escolher'),
            children: [
              for (final item in catalog!.entries)
                pick(
                  item.value,
                  subjects.contains(item.key),
                  () => setState(() {
                    if (!subjects.add(item.key)) subjects.remove(item.key);
                  }),
                  multi: true,
                ),
            ],
          ),
      ]),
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
      button(
        busy ? 'Criando…' : 'Criar sala',
        busy || catalog == null ? null : create,
        primary: true,
      ),
    ]),
  );
}
