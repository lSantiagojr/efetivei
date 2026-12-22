part of 'screens.dart';

const weekdays = [
  'segunda',
  'terça',
  'quarta',
  'quinta',
  'sexta',
  'sábado',
  'domingo',
];
const months = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];
const subjects = ['pt', 'dc', 'inf', 'mat', 'da'];

class _Plan extends StatefulWidget {
  const _Plan();
  @override
  State<_Plan> createState() => _PlanState();
}

class _PlanState extends State<_Plan> {
  int mode = 1;
  bool _showCalendar = false;
  final _chosenDays = <int>{};
  final _minutesField = TextEditingController(text: '30');
  @override
  void dispose() {
    _minutesField.dispose();
    super.dispose();
  }

  void _preset(Set<int> days, int minutes) => setState(() {
    _chosenDays
      ..clear()
      ..addAll(days);
    _minutesField.text = '$minutes';
  });
  DateTime? selected;
  PracticeSnapshot? bank;
  bool active = false;
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && !active) _refresh();
    active = visible;
  }

  Future<void> _refresh() async {
    final request = ++_request;
    final result = await _readPracticeBank(context);
    if (!mounted || request != _request) return;
    setState(() => bank = result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context,
        planner = c.s.planner,
        d = selected ?? planDay(c.s.now()),
        first = DateTime.utc(d.year, d.month);
    final base = mode == 0 ? first : d.subtract(Duration(days: d.weekday - 1));
    final offset = mode == 0 ? first.weekday - 1 : 0;
    final dayStudy = orderDayStudy(
      planner.onDay(d),
      bank,
      requireReviewMaterial: !d.isAfter(planDay(c.s.now())),
    );
    final items = dayStudy.blocks;
    final total = items.fold<int>(0, (sum, block) => sum + block.minutes);
    final done = _completedMinutes(c, items);

    void step(int n) => setState(
      () => selected = mode == 0
          ? DateTime.utc(d.year, d.month + n)
          : d.add(Duration(days: n * (mode == 1 ? 7 : 1))),
    );
    final size = MediaQuery.textScalerOf(c).scale(14);
    Widget dot(int i) => Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(shape: BoxShape.circle, color: c.tone(i)),
    );
    final desktop = isDesktop(c);
    final modes = Wrap(
      spacing: 8,
      children: [
        for (final (i, name) in ['Mensal', 'Semanal', 'Diário'].indexed)
          ChoiceChip(
            showCheckmark: true,
            label: Text(name),
            selected: mode == i,
            onSelected: (_) => setState(() {
              mode = i;
              _showCalendar = true;
            }),
          ),
      ],
    );
    final control = _PlanControl(
      onSaved: () => setState(() => selected = null),
    );
    final exchange = GoalScope.of(c).goal?.levels.isNotEmpty == true
        ? TextButton.icon(
            onPressed: planner.busy || planner.loading || planner.failed
                ? null
                : () async {
                    if (await _exchangePlan(c) && mounted) {
                      setState(() => selected = null);
                    }
                  },
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Compartilhar ou receber cronograma'),
          )
        : null;
    Widget dayCell(int i, [double? width]) {
      final day = base.add(Duration(days: i)),
          active = DateUtils.isSameDay(day, d),
          today = DateUtils.isSameDay(day, planDay(c.s.now()));
      return Semantics(
        selected: active,
        label: MaterialLocalizations.of(c).formatFullDate(day),
        child: InkWell(
          onTap: () => setState(() => selected = day),
          borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
          child: AnimatedContainer(
            duration: Motion.of(c),
            curve: Motion.curve,
            width: width,
            padding: const EdgeInsets.symmetric(vertical: 10),
            foregroundDecoration: active
                ? BoxDecoration(
                    border: Border.all(color: c.colors.primary, width: 2),
                    borderRadius: BorderRadius.circular(
                      RitmoTokens.actionRadius,
                    ),
                  )
                : null,
            decoration: BoxDecoration(
              color: active
                  ? c.colors.primaryContainer
                  : c.colors.primaryContainer.withValues(alpha: 0),
              borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
            ),
            child: Column(
              children: [
                Text(
                  '${day.day}',
                  style: c.tt.titleSmall?.copyWith(
                    color: active
                        ? c.colors.onPrimaryContainer
                        : today
                        ? c.colors.primary
                        : null,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 7,
                  child: Wrap(
                    spacing: 3,
                    children: [
                      for (final b in planner.onDay(day).take(4))
                        dot(b.activity.index % 5),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final dayCount = mode == 1 ? 7 : DateUtils.getDaysInMonth(d.year, d.month);
    final calendar = c.panel([
      Row(
        children: [
          IconButton(
            tooltip: 'Anterior',
            onPressed: () => step(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              '${months[d.month - 1]} de ${d.year}',
              textAlign: TextAlign.center,
              style: c.tt.titleMedium,
            ),
          ),
          IconButton(
            tooltip: 'Próximo',
            onPressed: () => step(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      if (mode != 2)
        if (desktop)
          Table(
            children: [
              TableRow(
                children: [
                  for (final name in ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'])
                    Center(child: c.hint(name)),
                ],
              ),
              for (var row = 0; row < (offset + dayCount + 6) ~/ 7; row++)
                TableRow(
                  children: [
                    for (var col = 0; col < 7; col++)
                      if (row * 7 + col < offset ||
                          row * 7 + col >= offset + dayCount)
                        const SizedBox.shrink()
                      else
                        dayCell(row * 7 + col - offset),
                  ],
                ),
            ],
          )
        else
          LayoutBuilder(
            builder: (_, box) {
              final width = max(48.0, max(size * 2.6, box.maxWidth / 7));
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width * 7 + .01,
                  child: Wrap(
                    children: [
                      for (final name in ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'])
                        SizedBox(
                          width: width,
                          child: Center(child: c.hint(name)),
                        ),
                      for (var i = 0; i < offset; i++) SizedBox(width: width),
                      for (var i = 0; i < dayCount; i++) dayCell(i, width),
                    ],
                  ),
                ),
              );
            },
          ),
    ], padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4));
    final agenda = <Widget>[
      c.label('${weekdays[d.weekday - 1]} · ${_date(d)}'),
      if (dayStudy.missingReview) c.hint(_nothingToReview),
      if (items.isEmpty && !dayStudy.missingReview && !planner.loading)
        c.hint(
          planner.hasWindow(d)
              ? 'Nenhum bloco neste dia.'
              : 'Sem cronograma para esta data.',
        ),
      if (items.isNotEmpty)
        c.panel([
          _Trail(items, onReturn: _refresh),
        ], padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6)),
    ];
    final back = c.action(
      'Voltar para hoje',
      () => setState(() => selected = null),
      soft: true,
    );
    if (desktop &&
        !_showCalendar &&
        planner.latest == null &&
        !planner.loading &&
        !planner.failed) {
      final perDay = parseDailyAvailability(_minutesField.text);
      final minutes = List.generate(
        7,
        (index) => _chosenDays.contains(index) ? perDay ?? 0 : 0,
      );
      final totalMinutes = minutes.fold(0, (sum, value) => sum + value);
      final goal = GoalScope.of(c).goal;
      final valid = perDay != null && perDay > 0 && totalMinutes > 0;
      final monday = planDay(c.s.now())
          .subtract(Duration(days: c.s.now().weekday - 1));
      return c.list([
        const SizedBox(height: 8),
        Text('Plano', style: c.tt.headlineMedium),
        modes,
        const SizedBox(height: 24),
        _StudyDesktopSplit(
          equalHeight: true,
          leading: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: c.panel([
                  Text('Escolha seus dias de estudo', style: c.tt.titleLarge),
                  c.hint(
                    '${_date(monday)} a ${_date(monday.add(const Duration(days: 6)))}',
                  ),
                  gap,
                  Row(
                    children: [
                      for (final (index, name) in [
                        'Seg',
                        'Ter',
                        'Qua',
                        'Qui',
                        'Sex',
                        'Sáb',
                        'Dom',
                      ].indexed)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: FilterChip(
                              labelPadding: EdgeInsets.zero,
                              showCheckmark: false,
                              label: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(name, style: c.tt.bodySmall),
                                  Text(
                                    '${monday.add(Duration(days: index)).day}',
                                  ),
                                  Icon(
                                    _chosenDays.contains(index)
                                        ? Icons.check
                                        : Icons.add,
                                    size: 16,
                                  ),
                                ],
                              ),
                              selected: _chosenDays.contains(index),
                              onSelected: (selected) => setState(() {
                                if (selected) {
                                  _chosenDays.add(index);
                                } else {
                                  _chosenDays.remove(index);
                                }
                              }),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (MediaQuery.sizeOf(c).height >= 900) ...[
                    gap,
                    c.hint('Experimente uma rotina e ajuste como quiser.'),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () => _preset({0, 2, 4}, 30),
                          child: const Text('Seg, qua e sex · 30 min'),
                        ),
                        OutlinedButton(
                          onPressed: () => _preset({0, 1, 2, 3, 4}, 20),
                          child: const Text('Dias úteis · 20 min'),
                        ),
                      ],
                    ),
                  ],
                  gap,
                  TextField(
                    controller: _minutesField,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Minutos por dia de estudo',
                      errorText: perDay == null || perDay == 0
                          ? 'Use de 1 a 1440 minutos.'
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  gap,
                  c.hint('Os dias sem marcação ficam livres.'),
                  if (goal != null && goal.levels.isNotEmpty) ...[
                    _PlanControl(
                      initialMinutes: minutes,
                      label: 'Ajustar dia a dia',
                      onSaved: () => setState(() => selected = null),
                    ),
                    ?exchange,
                  ],
                ]),
              ),
              const _GoalCard(),
            ],
          ),
          trailing: c.panel([
            Text('Prévia da semana', style: c.tt.titleLarge),
            gap,
            Text(
              valid
                  ? '${_span(totalMinutes)} · ${_chosenDays.length} ${_chosenDays.length == 1 ? 'dia' : 'dias'} de estudo'
                  : 'Selecione um dia para começar.',
              style: c.tt.headlineSmall,
            ),
            gap,
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (index, value) in minutes.indexed)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        children: [
                          c.hint(value == 0 ? '—' : '$value min'),
                          const SizedBox(height: 4),
                          Container(
                            height: value == 0 ? 4 : 72,
                            decoration: BoxDecoration(
                              color: value == 0
                                  ? c.colors.outlineVariant
                                  : c.colors.primary,
                              borderRadius: BorderRadius.circular(
                                RitmoTokens.actionRadius,
                              ),
                            ),
                          ),
                          c.hint(
                            [
                              'Seg',
                              'Ter',
                              'Qua',
                              'Qui',
                              'Sex',
                              'Sáb',
                              'Dom',
                            ][index],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            gap,
            c.line(
              Icons.menu_book_outlined,
              'Leitura e questões',
              'Os blocos respeitam o tempo de cada dia.',
            ),
            c.line(
              Icons.replay,
              'Revisões',
              'Retome os assuntos em que tiver dificuldade.',
            ),
            if (MediaQuery.sizeOf(c).height >= 900)
              c.line(
                Icons.style_outlined,
                'Flashcards',
                'Revise os conceitos durante o estudo.',
              ),
            gap,
            if (goal == null || goal.levels.isEmpty)
              c.hint('Defina seu objetivo e as matérias para gerar os blocos.'),
            if (goal == null || goal.levels.isEmpty)
              c.action('Conferir cronograma', null)
            else
              _PlanControl(
                initialMinutes: minutes,
                enabled: valid,
                label: 'Conferir cronograma',
                onSaved: () => setState(() => selected = null),
              ),
            gap,
            c.hint('Sem cronograma para esta data.'),
          ]),
        ),
      ]);
    }
    if (desktop) {
      return c.list([
        const SizedBox(height: 8),
        Text('Plano', style: c.tt.headlineMedium),
        modes,
        const SizedBox(height: 24),
        _StudyDesktopSplit(
          equalHeight: true,
          leading: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (planner.latest == null && !planner.loading && !planner.failed)
                TextButton(
                  onPressed: () => setState(() => _showCalendar = false),
                  child: const Text('Montar minha semana'),
                ),
              Expanded(child: calendar),
              back,
              gap,
              control,
              ?exchange,
            ],
          ),
          trailing: RiseIn(
            distance: 12,
            child: c.panel([
              ...agenda,
              if (total > 0) ...[
                gap,
                c.hint('${_span(done)} de ${_span(total)} concluídos'),
                c.hint(
                  '${items.where((b) => b.state == CalendarBlockState.completed).length} de ${items.length} blocos',
                ),
                SmoothProgress(done / total, label: 'Progresso do dia'),
              ],
            ]),
          ),
        ),
      ]);
    }
    return c.list([
      c.heading('Plano'),
      modes,
      gap,
      control,
      ?exchange,
      gap,
      calendar,
      ...agenda,
      gap,
      back,
    ]);
  }
}

class _StudyDesktopSplit extends StatelessWidget {
  const _StudyDesktopSplit({
    required this.leading,
    required this.trailing,
    this.equalHeight = false,
    this.screenHeight = true,
  });
  final bool equalHeight;

  /// Com [equalHeight], ocupa boa parte da altura da tela em monitores altos.
  final bool screenHeight;
  final Widget leading, trailing;
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final row = Row(
      crossAxisAlignment: equalHeight
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: width >= wideDesktopBreakpoint
              ? 116
              : width >= expandedDesktopBreakpoint
              ? 112
              : 110,
          child: leading,
        ),
        SizedBox(
          width: width >= wideDesktopBreakpoint
              ? 16
              : width >= expandedDesktopBreakpoint
              ? 12
              : 10,
        ),
        Expanded(flex: 100, child: trailing),
      ],
    );
    if (!equalHeight) return row;
    if (!screenHeight) return IntrinsicHeight(child: row);
    final height = MediaQuery.sizeOf(context).height;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: height >= 900 ? (height * .72).clamp(650.0, 820.0) : 0,
      ),
      child: IntrinsicHeight(child: row),
    );
  }
}
