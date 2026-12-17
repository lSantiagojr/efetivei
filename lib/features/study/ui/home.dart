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
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: RitmoTokens.minimumTapSize,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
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
      c.panel(
        [
          Stack(
            children: [
              SizedBox(
                width: double.infinity,
                height: 164,
                child: SvgPicture.asset(
                  'assets/ritmo.svg',
                  fit: BoxFit.cover,
                  alignment: Alignment.bottomRight,
                ),
              ),
              Positioned(
                left: 18,
                top: 16,
                child: Text(
                  'Hoje',
                  style: c.tt.headlineMedium?.copyWith(
                    color: Illustration.white,
                  ),
                ),
              ),
            ],
          ),
          const Padding(padding: EdgeInsets.all(16), child: _TodayPlan()),
        ],
        padding: EdgeInsets.zero,
        radius: RitmoTokens.heroRadius,
      ),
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
      return c.panel(
        [
          c.line(
            Icons.flag_outlined,
            'Definir meu objetivo',
            'Concurso, banca e matérias para montar seu plano.',
          ),
        ],
        tap: () => openGoalForm(c),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
    final panel = days != null && days <= 7
        ? Illustration.tint(c.colors, tone)
        : c.colors.surfaceContainerLow;
    final details = Column(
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
          color: Illustration.readableText(c.colors.onSurfaceVariant, panel),
        ),
      ],
    );
    final label = days == null
        ? null
        : days < 0
        ? 'Encerrada'
        : days == 0
        ? 'Hoje'
        : days == 1
        ? 'Amanhã'
        : '$days dias';
    final overlay = tone.withValues(alpha: .12);
    final badge = label == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: overlay,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              style: c.tt.titleSmall?.copyWith(
                color: Illustration.readableText(tone, panel, overlay: overlay),
              ),
            ),
          );
    return c.panel(tap: () => openGoalForm(c), [
      Row(
        children: [
          IconBadge(Icons.flag_outlined, color: tone),
          gapX,
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                if (badge == null) return details;
                final remaining =
                    box.maxWidth -
                    textWidth(context, label!, c.tt.titleSmall) -
                    24;
                if (remaining <
                    MediaQuery.textScalerOf(context).scale(15) * 5) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [details, gap, badge],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: details),
                    badge,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ], color: panel);
  }
}
