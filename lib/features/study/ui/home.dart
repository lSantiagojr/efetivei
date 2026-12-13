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
          if (MediaQuery.sizeOf(c).width > 330)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 9),
              decoration: BoxDecoration(
                color: c.tone(1).withValues(alpha: .1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.local_fire_department_outlined,
                    color: c.tone(1),
                    size: 16,
                  ),
                  Text(
                    ' 6 dias',
                    style: c.tt.labelSmall?.copyWith(color: c.tone(1)),
                  ),
                ],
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
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PRÓXIMO BLOCO',
                style: c.tt.labelSmall?.copyWith(
                  color: c.colors.primary,
                  letterSpacing: 1.15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Text('Português · Crase', style: c.tt.titleLarge),
              const SizedBox(height: 4),
              c.hint('10 questões · nível médio · cerca de 20 min'),
              gap,
              c.action(
                s.count('trainingDone') > 0
                    ? 'Refazer treino'
                    : 'Iniciar treino · 20 min',
                () => _tool(c, 0),
                icon: Icons.play_arrow,
              ),
            ],
          ),
        ),
      ], padding: EdgeInsets.zero),
      Row(
        children: [
          Expanded(child: c.label('Plano de hoje')),
          Text(
            '${s.studied} / 45 min',
            style: c.tt.titleSmall?.copyWith(color: c.colors.primary),
          ),
        ],
      ),
      LinearProgressIndicator(
        value: s.studied / 45,
        borderRadius: BorderRadius.circular(8),
        minHeight: 8,
      ),
      const SizedBox(height: 5),
      c.line(
        Icons.check,
        'Revisão',
        'Caderno de erros',
        end: '10 min',
        i: 2,
        tap: () => _tool(c, 5),
      ),
      rule,
      c.line(
        s.count('trainingDone') == 1 ? Icons.check : Icons.menu_book_outlined,
        'Português',
        'Treino de crase',
        end: '20 min',
        tap: () => _tool(c, 0),
      ),
      rule,
      c.line(
        s.count('cards') >= entries('FLASH').length
            ? Icons.check
            : Icons.copy_outlined,
        'Flashcards',
        'Direitos fundamentais',
        end: '15 min',
        i: 1,
        tap: () => _tool(c, 2),
      ),
      gap,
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
