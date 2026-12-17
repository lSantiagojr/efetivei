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
    return c.list([
      c.heading('Plano'),
      Wrap(
        spacing: 8,
        children: [
          for (final (i, name) in ['Mensal', 'Semanal', 'Diário'].indexed)
            ChoiceChip(
              showCheckmark: true,
              label: Text(name),
              selected: mode == i,
              onSelected: (_) => setState(() => mode = i),
            ),
        ],
      ),
      gap,
      _PlanControl(onSaved: () => setState(() => selected = null)),
      if (GoalScope.of(c).goal?.levels.isNotEmpty == true)
        TextButton.icon(
          onPressed: planner.busy || planner.loading || planner.failed
              ? null
              : () async {
                  if (await _exchangePlan(c) && mounted) {
                    setState(() => selected = null);
                  }
                },
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Compartilhar ou receber cronograma'),
        ),
      gap,
      c.panel([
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
                      for (int i = 0; i < offset; i++) SizedBox(width: width),
                      for (
                        int i = 0;
                        i <
                            (mode == 1
                                ? 7
                                : DateUtils.getDaysInMonth(d.year, d.month));
                        i++
                      )
                        Builder(
                          builder: (_) {
                            final day = base.add(Duration(days: i)),
                                active = DateUtils.isSameDay(day, d),
                                today = DateUtils.isSameDay(
                                  day,
                                  planDay(c.s.now()),
                                );
                            return Semantics(
                              selected: active,
                              label: MaterialLocalizations.of(c)
                                  .formatFullDate(day),
                              child: InkWell(
                                onTap: () => setState(() => selected = day),
                                borderRadius: BorderRadius.circular(
                                  RitmoTokens.actionRadius,
                                ),
                                child: AnimatedContainer(
                                  duration: Motion.of(c),
                                  curve: Motion.curve,
                                  width: width,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  foregroundDecoration: active
                                      ? BoxDecoration(
                                          border: Border.all(
                                            color: c.colors.primary,
                                            width: 2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            RitmoTokens.actionRadius,
                                          ),
                                        )
                                      : null,
                                  decoration: BoxDecoration(
                                    color: active
                                        ? c.colors.primaryContainer
                                        : c.colors.primaryContainer.withValues(
                                            alpha: 0,
                                          ),
                                    borderRadius: BorderRadius.circular(
                                      RitmoTokens.actionRadius,
                                    ),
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
                                            for (final b
                                                in planner.onDay(day).take(4))
                                              dot(b.activity.index % 5),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ], padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4)),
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
      gap,
      c.action(
        'Voltar para hoje',
        () => setState(() => selected = null),
        soft: true,
      ),
    ]);
  }
}
