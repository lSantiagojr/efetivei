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
  @override
  Widget build(BuildContext context) {
    final c = context,
        planner = c.s.planner,
        d = selected ?? planDay(c.s.now()),
        first = DateTime.utc(d.year, d.month);
    final base = mode == 0 ? first : d.subtract(Duration(days: d.weekday - 1));
    final offset = mode == 0 ? first.weekday - 1 : 0;
    final items = planner.onDay(d);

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
        spacing: 5,
        children: [
          for (final (i, name) in ['Mensal', 'Semanal', 'Diário'].indexed)
            ChoiceChip(
              showCheckmark: false,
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
                                active = DateUtils.isSameDay(day, d);
                            return Semantics(
                              selected: active,
                              label: MaterialLocalizations.of(c)
                                  .formatFullDate(day),
                              child: InkWell(
                                onTap: () => setState(() => selected = day),
                                child: Container(
                                  width: width,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? c.colors.primaryContainer
                                        : null,
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        '${day.day}',
                                        style: c.tt.titleSmall,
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
      if (items.isEmpty && !planner.loading)
        c.hint(
          planner.hasWindow(d)
              ? 'Nenhum bloco neste dia.'
              : 'Sem cronograma para esta data.',
        ),
      for (final block in items) _BlockTile(block),
      gap,
      c.action(
        'Voltar para hoje',
        () => setState(() => selected = null),
        soft: true,
      ),
    ]);
  }
}
