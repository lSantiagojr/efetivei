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
  List<int> blocks(DateTime d) => DateUtils.isSameDay(d, context.s.now())
      ? [0, 1, 0]
      : const [
          [0, 1],
          [2, 3, 0],
          [4, 0],
          [1, 2],
          [3, 4, 0],
          [0, 1],
          <int>[],
        ][d.weekday - 1];
  @override
  Widget build(BuildContext context) {
    final c = context,
        d = selected ?? DateUtils.dateOnly(c.s.now()),
        first = DateTime(d.year, d.month);
    final base = mode == 0 ? first : d.subtract(Duration(days: d.weekday - 1));
    final offset = mode == 0 ? first.weekday - 1 : 0;
    final items = blocks(d);
    final today = DateUtils.isSameDay(d, c.s.now());
    void step(int n) => setState(
      () => selected = mode == 0
          ? DateTime(d.year, d.month + n)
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
      Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          for (final (i, k) in subjects.indexed)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                dot(i),
                const SizedBox(width: 5),
                Flexible(child: c.hint(_subject(k))),
              ],
            ),
        ],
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
                                            for (final j in blocks(day)) dot(j),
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
      if (items.isEmpty) c.hint('Dia de descanso.'),
      for (final (i, k) in items.indexed) ...[
        c.line(
          [
            Icons.menu_book_outlined,
            Icons.copy,
            Icons.computer,
            Icons.calculate_outlined,
            Icons.balance,
          ][k],
          _subject(subjects[k]),
          today
              ? [
                  'Treino de crase',
                  'Direitos fundamentais',
                  'Caderno de erros',
                ][i]
              : catalog['TOPICS'][subjects[k]][(d.day + i) %
                    (catalog['TOPICS'][subjects[k]] as List).length],
          i: k,
          end: '${19 + i}:00\n${today ? [20, 15, 10][i] : 30} min',
          tap: () => _tool(c, today ? [0, 2, 5][i] : 6),
        ),
        rule,
      ],
      gap,
      c.action(
        'Voltar para hoje',
        () => setState(() => selected = null),
        soft: true,
      ),
    ]);
  }
}
