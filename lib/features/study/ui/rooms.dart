part of 'screens.dart';

String drawRoomTheme(Session s) {
  final topics = entries('TEMAS');
  return topics[s.random.nextInt(topics.length)]['t'];
}

Widget? roomEssayView(Room room, String theme, DateTime start) {
  final index = entries('TEMAS').indexWhere((item) => item['t'] == theme);
  if (index < 0) return null;
  room.essay ??= Essay(index, room.minutes)..start(start, room.deadline);
  return _EssayView(room.essay!, room: room);
}

const _modes = ['Sem redação', 'Ao vivo', 'Antecipada'];

class _Rooms extends StatefulWidget {
  const _Rooms();
  @override
  State<_Rooms> createState() => _RoomsState();
}

class _RoomsState extends State<_Rooms> {
  bool code = false;
  String input = '';
  final field = FocusNode();

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  /// Mostra o campo, se ainda não estiver na tela, e já abre o teclado.
  void askCode() {
    setState(() => code = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) field.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s;
    final live = s.rooms.where((r) => r.active),
        upcoming =
            s.rooms.where((r) => !r.active && r.start.isAfter(s.now())).toList()
              ..sort((a, b) => a.start.compareTo(b.start));
    void join() {
      final matching = s.rooms.where(
        (r) => r.code == input.trim().toUpperCase(),
      );
      if (matching.isEmpty) {
        c.message('Nenhuma sala com esse código neste aparelho.');
        return;
      }
      _lobby(c, matching.first);
    }

    return c.list([
      c.heading('Salas'),
      for (final r in live)
        c.panel([
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                '● Ao vivo',
                style: c.tt.labelSmall?.copyWith(color: c.tone(2)),
              ),
              c.hint('1 participante'),
            ],
          ),
          c.label(r.name),
          Text(
            r.essay == null
                ? 'Questões · rodada em grupo'
                : 'Redação em andamento',
          ),
          gap,
          c.action(
            'Entrar na sala',
            () => _lobby(c, r),
            icon: Icons.arrow_forward,
          ),
        ]),
      c.panel([
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => c.push(const _Create()),
              icon: const Icon(Icons.add),
              label: const Text('Criar sala'),
            ),
            FilledButton.tonal(
              onPressed: askCode,
              child: const Text('Inserir código'),
            ),
          ],
        ),
        if (code || live.isEmpty) ...[
          gap,
          LayoutBuilder(
            builder: (context, box) {
              const label = 'Código da sala';
              final above =
                  textWidth(context, label, c.tt.bodyLarge) >
                  box.maxWidth - RitmoTokens.minimumTapSize - 24;
              return TextField(
                focusNode: field,
                decoration: InputDecoration(
                  labelText: label,
                  floatingLabelBehavior: above
                      ? FloatingLabelBehavior.always
                      : null,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: join,
                    tooltip: 'Entrar',
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ),
                textCapitalization: TextCapitalization.characters,
                onChanged: (v) => input = v,
                onSubmitted: (_) => join(),
              );
            },
          ),
        ],
      ]),
      c.label('Próximos encontros'),
      if (upcoming.isEmpty) ...[
        c.hint('Nenhum encontro agendado.'),
        const SizedBox(height: 24),
      ],
      for (final r in upcoming.take(2))
        c.panel([
          Row(
            children: [
              Icon(Icons.calendar_today_outlined, color: c.colors.primary),
              gapX,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: c.tt.titleMedium),
                    c.hint(
                      '${_date(r.start)} às ${_hour(r.start)} · ${_modes[r.mode]}',
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ], tap: () => _lobby(c, r)),
      c.panel([
        c.label('Minhas salas'),
        if (s.rooms.isEmpty) c.hint('Você ainda não criou nenhuma sala.'),
        for (final r in s.rooms)
          c.line(
            r.mode == 0 ? Icons.people_outline : Icons.edit_outlined,
            r.name,
            '${r.code} · ${_modes[r.mode]}',
            i: r.mode,
            tap: () => _lobby(c, r),
          ),
      ]),
      c.panel([
        c.label('Amigos'),
        c.hint('Você ainda não adicionou amigos.'),
      ], tap: () => GoRouter.maybeOf(c)?.push('/amigos')),
      c.hint(
        'Sala local. Entre com o Google e conecte-se à internet para estudar em outros aparelhos. Esta sala some ao fechar o app.',
      ),
    ]);
  }
}

class _Create extends StatefulWidget {
  const _Create({this.mode = 0});
  final int mode;
  @override
  State<_Create> createState() => _CreateState();
}

class _CreateState extends State<_Create> {
  String name = '';
  late int mode = widget.mode;
  int minutes = 60, seconds = 60;
  bool schedule = true, auto = false, anonymous = true;
  DateTime? start, deadline;
  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s;
    start ??= DateUtils.dateOnly(s.now())
        .add(const Duration(days: 1, hours: 19));
    deadline ??= start!.subtract(const Duration(hours: 2));
    Widget choices(
      List<String> names,
      int selected,
      ValueChanged<int> select,
    ) => Wrap(
      spacing: 5,
      children: [
        for (final (i, label) in names.indexed)
          ChoiceChip(
            label: Text(label),
            showCheckmark: false,
            selected: selected == i,
            onSelected: (_) => setState(() => select(i)),
          ),
      ],
    );
    Future<void> when(bool due) async {
      final value = due ? deadline! : start!;
      final day = await showDatePicker(
        context: c,
        initialDate: value,
        firstDate: DateUtils.dateOnly(s.now()),
        lastDate: s.now().add(const Duration(days: 730)),
      );
      if (day == null || !c.mounted) return;
      final time = await showTimePicker(
        context: c,
        initialTime: TimeOfDay.fromDateTime(value),
      );
      if (time == null || !mounted) return;
      final chosen = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      );
      setState(() {
        if (due) {
          deadline = chosen;
        } else {
          start = chosen;
          deadline = chosen.subtract(const Duration(hours: 2));
        }
      });
    }

    void create() {
      if (name.trim().isEmpty) {
        c.message('Informe o nome da sala.');
        return;
      }
      if (schedule && !start!.isAfter(s.now())) {
        c.message('Escolha um horário futuro.');
        return;
      }
      if (mode == 2 &&
          (!deadline!.isAfter(s.now()) || !deadline!.isBefore(start!))) {
        c.message('O prazo deve ficar entre agora e a reunião.');
        return;
      }
      final room = Room(
        name.trim(),
        schedule ? start! : s.now(),
        code: List.generate(
          6,
          (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[s.random.nextInt(32)],
        ).join(),
        mode: mode,
        minutes: minutes,
        anonymous: anonymous,
        seconds: auto ? seconds : 0,
        deadline: mode == 2 ? deadline : null,
      );
      s.change(() => s.rooms.insert(0, room));
      final nav = Navigator.of(c);
      nav.pop();
      _lobby(nav.context, room);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Criar sala')),
      body: c.list([
        TextFormField(
          initialValue: name,
          maxLength: 32,
          decoration: const InputDecoration(
            labelText: 'Nome da sala',
            hintText: 'Ex.: Português de quinta',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => name = v,
        ),
        c.label('Redação'),
        for (final (i, t) in _modes.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OptionTile(
              leading: Icon(switch (i) {
                0 => Icons.quiz_outlined,
                1 => Icons.edit_outlined,
                _ => Icons.schedule,
              }),
              state: i == mode ? OptionState.selected : OptionState.neutral,
              onTap: () => setState(() {
                mode = i;
                if (i == 2) schedule = true;
              }),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t),
                  const SizedBox(height: 8),
                  Text(
                    [
                      'Apenas questões em grupo.',
                      'Mesmo tema e tempo para todos na rodada.',
                      'Cada pessoa escreve antes da reunião.',
                    ][i],
                  ),
                ],
              ),
            ),
          ),
        if (mode != 0) ...[
          c.label('Duração da redação'),
          choices(
            ['30 min', '45 min', '60 min', '90 min'],
            [30, 45, 60, 90].indexOf(minutes),
            (i) => minutes = [30, 45, 60, 90][i],
          ),
        ],
        c.label('Avanço das questões'),
        choices(
          ['Anfitrião', 'Automático'],
          auto ? 1 : 0,
          (i) => auto = i == 1,
        ),
        if (auto)
          choices(
            ['30 s', '60 s', '90 s'],
            seconds ~/ 30 - 1,
            (i) => seconds = (i + 1) * 30,
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Respostas anônimas'),
          subtitle: const Text('Apenas totais da turma ao final, sem ranking.'),
          value: anonymous,
          onChanged: (v) => setState(() => anonymous = v),
        ),
        if (mode != 2)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Agendar encontro'),
            value: schedule,
            onChanged: (v) => setState(() => schedule = v),
          ),
        if (schedule)
          c.line(
            Icons.calendar_month,
            'Encontro',
            '${_date(start!)} às ${_hour(start!)}',
            tap: () => when(false),
          ),
        if (mode == 2)
          c.line(
            Icons.schedule,
            'Prazo para a foto',
            '${_date(deadline!)} às ${_hour(deadline!)}',
            tap: () => when(true),
          ),
        c.label('Convidar amigos'),
        c.hint('Você ainda não adicionou amigos.'),
        gap,
        c.action('Criar sala', create),
        gap,
        c.hint('A sala fica só neste aparelho. Nenhum convite será enviado.'),
      ]),
    );
  }
}

void _lobby(BuildContext c, Room room) => c.page(room.name, (c) {
  final s = c.s;
  final e = room.essay;
  return c.list([
    c.panel([
      c.label('Código · ${room.code}'),
      Text('${_date(room.start)} às ${_hour(room.start)}'),
      gap,
      c.hint('1 participante · ${room.anonymous ? "anônima" : "identificada"}'),
    ], color: c.colors.primaryContainer),
    if (room.mode != 0)
      c.panel([
        c.label('Redação · ${_modes[room.mode]}'),
        Text('${room.minutes} minutos · no papel'),
        gap,
        c.hint(
          room.mode == 1
              ? 'O tema é revelado ao iniciar a rodada.'
              : 'Entregue até ${_date(room.deadline!)} às ${_hour(room.deadline!)}. Seu relógio inicia ao revelar o tema.',
        ),
        gap,
        c.action(
          e != null
              ? (e.saved ? 'Ver entrega' : 'Retomar redação')
              : room.mode == 1
              ? 'Iniciar e revelar tema'
              : 'Iniciar minha redação',
          () async {
            if (e == null &&
                !await _confirm(
                  c,
                  'Revelar tema?',
                  'O tempo começa agora e continua mesmo se sair da tela.',
                )) {
              return;
            }
            if (!c.mounted) return;
            if (e == null &&
                room.deadline != null &&
                !s.now().isBefore(room.deadline!)) {
              c.message('O prazo já terminou.');
              return;
            }
            c.push(_EssayView(s.startEssay(room), room: room));
          },
        ),
        if (e?.shared == true) ...[
          c.label('Mural · ${s.name}'),
          Image.memory(e!.image!, height: 200),
        ],
      ]),
    c.panel([
      c.label('Questões · rodada de $_roundSize'),
      c.hint(
        room.seconds == 0
            ? 'Avanço pelo anfitrião'
            : 'Avanço automático · ${room.seconds} s por questão',
      ),
      gap,
      c.action(room.done ? 'Resultado da turma' : 'Entrar na rodada', () async {
        await c.push(_RoomRound(room));
        s.change(() {
          room.advanceClock(s.now());
        });
      }, soft: room.mode != 0),
    ]),
    c.label('Participantes'),
    c.line(Icons.person_outline, s.name, 'Anfitrião'),
    c.hint('Ninguém mais entrou nesta sala.'),
  ]);
});
