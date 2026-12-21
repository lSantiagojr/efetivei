part of 'screens.dart';

String drawRoomTheme(Session s) {
  final topics = entries('TEMAS');
  return topics[s.random.nextInt(topics.length)]['t'];
}

Widget? roomEssayView(Room room, String theme, DateTime start) {
  final index = entries('TEMAS').indexWhere((item) => item['t'] == theme);
  if (index < 0) return null;
  if (room.essay?.topic != index) {
    room.essay = Essay(index, room.minutes)..start(start, room.deadline);
  }
  return _EssayView(room.essay!, room: room);
}

class _Rooms extends StatefulWidget {
  const _Rooms();
  @override
  State<_Rooms> createState() => _RoomsState();
}

class _RoomsState extends State<_Rooms> {
  bool busy = false;
  Future<void> login() async {
    final account = context.account;
    if (account == null || !account.googleEnabled) {
      context.message('O acesso com Google está indisponível nesta versão.');
      return;
    }
    setState(() => busy = true);
    final result = await loginAction(account)
        .run((step: LoginStep.google, email: '', code: ''));
    if (!mounted) return;
    setState(() => busy = false);
    if (result is ActionFailure) {
      context.message('Confira a conexão e tente entrar de novo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = RitmoTokens.of(context);
    final desktop = isDesktop(context);
    final invitation = <Widget>[
      RiseIn(
        child: context.panel(
          [
            const RoomInviteArt(),
            Text(
              'Bora estudar em turma?',
              style: context.tt.headlineSmall?.copyWith(
                color: look.onHighlight,
              ),
            ),
            Text(
              'Escolha os assuntos e convide até 9 pessoas pelo código da sala.',
              style: TextStyle(color: look.onHighlight),
            ),
          ],
          color: look.highlight,
          radius: RitmoTokens.highlightRadius,
        ),
      ),
    ];
    final benefits = <Widget>[
      gap,
      context.label('No seu ritmo ou em grupo'),
      const Text('Faça a prova com tempo total ou avance junto com a turma.'),
      gap,
      context.label('Um próximo passo'),
      const Text(
        'Veja seu resultado, reveja as questões e treine a matéria que merece atenção.',
      ),
      gap,
      PressFeedback(
        onPressed: busy ? null : login,
        builder: (press) => FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
          onPressed: press,
          child: Text(busy ? 'Entrando…' : 'Entrar com Google'),
        ),
      ),
    ];
    if (desktop) {
      return context.list([
        context.heading('Salas'),
        Row(
          key: const ValueKey('rooms-guest-desktop'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 135,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: invitation,
              ),
            ),
            const SizedBox(width: RitmoTokens.sectionGap),
            Expanded(flex: 100, child: context.panel(benefits)),
          ],
        ),
      ]);
    }
    return context.list([context.heading('Salas'), ...invitation, ...benefits]);
  }
}
