part of 'screens.dart';

Widget _avatar(Uint8List? image, [double size = 40]) => ClipOval(
  child: SizedBox.square(
    dimension: size,
    child: image == null
        ? SvgPicture.asset('assets/avatar.svg')
        : Image.memory(image, fit: BoxFit.cover),
  ),
);

class _Home extends StatelessWidget {
  const _Home();
  @override
  Widget build(BuildContext context) {
    final c = context, s = c.s, now = s.now();
    return c.list([
      Row(
        children: [
          IconButton(
            tooltip: 'Abrir menu',
            onPressed: Scaffold.of(c).openDrawer,
            icon: const Icon(Icons.menu),
          ),
          Expanded(
            child: InkWell(
              onTap: () => _profile(c),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.hasOwnName ? 'Olá, ${s.name}' : 'Olá!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: c.tt.titleMedium,
                  ),
                  c.hint(
                    '${weekdays[now.weekday - 1]}, ${now.day} de ${months[now.month - 1]}',
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Abrir perfil',
            onPressed: () => _profile(c),
            padding: const EdgeInsets.all(4),
            icon: _avatar(s.avatar),
          ),
        ],
      ),
      gap,
      c.panel([
        Stack(
          children: [
            SizedBox(
              width: double.infinity,
              height: 150,
              child: SvgPicture.asset('assets/ritmo.svg', fit: BoxFit.fill),
            ),
            Positioned(
              left: 18,
              top: 16,
              child: Text(
                'Hoje',
                style: c.tt.headlineSmall?.copyWith(color: Illustration.white),
              ),
            ),
          ],
        ),
        const Padding(padding: EdgeInsets.all(16), child: _TodayPlan()),
      ], padding: EdgeInsets.zero),
      const _GoalCard(),
    ]);
  }
}

/// Cartão do objetivo na Home: contagem até a prova ou convite para definir.
class _GoalCard extends StatelessWidget {
  const _GoalCard();
  @override
  Widget build(BuildContext context) {
    final c = context, goal = GoalScope.of(c).goal;
    if (goal == null) {
      return InkWell(
        onTap: () => openGoalForm(c),
        child: c.panel([
          Row(
            children: [
              c.iconBox(Icons.flag_outlined, 0),
              gapX,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Definir meu objetivo', style: c.tt.titleSmall),
                    c.hint('Concurso, banca e matérias para montar seu plano.'),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ]),
      );
    }
    final exam = goal.examDate;
    final days = exam == null
        ? null
        : DateUtils.dateOnly(exam)
              .difference(DateUtils.dateOnly(c.s.now()))
              .inDays;
    final tone = c.tone(
      days == null || days > 30
          ? 0
          : days <= 7
          ? 5
          : 1,
    );
    return InkWell(
      onTap: () => openGoalForm(c),
      child: c.panel([
        Row(
          children: [
            Icon(Icons.flag_outlined, color: tone),
            gapX,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(goal.title, style: c.tt.titleSmall),
                  c.hint(
                    goal.source == GoalOrigin.general
                        ? 'Só estudando'
                        : exam != null
                        ? 'Prova · ${_date(exam)}/${exam.year} · ${goal.boardLabel}'
                        : goal.noNotice
                        ? 'Ainda sem edital · ${goal.boardLabel}'
                        : 'Data da prova a definir · ${goal.boardLabel}',
                  ),
                ],
              ),
            ),
            if (days != null)
              Flexible(
                flex: 0,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    days < 0
                        ? 'Encerrada'
                        : days == 0
                        ? 'Hoje'
                        : days == 1
                        ? 'Amanhã'
                        : '$days dias',
                    style: c.tt.titleSmall?.copyWith(color: tone),
                  ),
                ),
              ),
          ],
        ),
      ], color: days != null && days <= 7 ? tone.withValues(alpha: .1) : null),
    );
  }
}
