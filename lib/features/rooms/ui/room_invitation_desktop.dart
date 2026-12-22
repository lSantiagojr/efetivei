import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/rise_in.dart';
import 'avatar.dart';
import 'controls.dart';
import 'podium.dart';

/// Demonstração local: as respostas existem apenas enquanto a tela está aberta.
class RoomInvitationDesktop extends StatefulWidget {
  const RoomInvitationDesktop({
    super.key,
    required this.login,
    required this.practice,
    required this.busy,
  });

  final VoidCallback login;
  final VoidCallback practice;
  final bool busy;

  @override
  State<RoomInvitationDesktop> createState() => _RoomInvitationDesktopState();
}

class _RoomInvitationDesktopState extends State<RoomInvitationDesktop> {
  int? choice;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tall = MediaQuery.sizeOf(context).height >= 900;
    return Row(
      key: const ValueKey('rooms-guest-desktop'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: socialLeadingFlex(context),
          child: stack([
            RiseIn(
              child: panel([
                heading(context, Icons.groups_outlined, 'Estude com a turma'),
                const Text(
                  'Crie uma sala para até dez pessoas ou entre com o código de um amigo.',
                ),
                panel([
                  section(context, 'Português de quarta'),
                  const Text('Sala de exemplo'),
                  Row(
                    children: [
                      for (final name in ['Lia', 'Caio', 'Bia'])
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: RoomAvatar({'name': name}, radius: 18),
                        ),
                      const Expanded(child: Text('3 participantes')),
                    ],
                  ),
                  const Text('10 questões · Crase · 20 minutos no total'),
                ], color: colors.primaryContainer),
                if (tall) ...[
                  section(context, 'Experimente uma questão da sala'),
                  const Text('A turma voltou ___ escola para estudar.'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (index, label) in [
                        'A · a',
                        'B · à',
                        'C · há',
                      ].indexed)
                        ChoiceChip(
                          label: Text(label),
                          selected: choice == index,
                          onSelected: (_) => setState(() => choice = index),
                        ),
                    ],
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      choice == null
                          ? 'A resposta de exemplo não entra no histórico.'
                          : '${choice == 1 ? 'Isso!' : 'Gabarito B.'} A preposição “a” se une ao artigo de “escola”.',
                    ),
                  ),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    button(
                      widget.busy ? 'Entrando…' : 'Entrar com Google',
                      widget.busy ? null : widget.login,
                      primary: true,
                    ),
                    button('Treinar sem conta', widget.practice),
                  ],
                ),
              ]),
            ),
            panel([
              section(context, 'Dois jeitos de jogar'),
              heading(context, Icons.timer_outlined, 'Prova com tempo total'),
              const Text('Cada pessoa usa o tempo como quiser.'),
              heading(context, Icons.groups_outlined, 'Anfitrião conduz'),
              const Text('A turma responde e avança em conjunto.'),
            ]),
          ]),
        ),
        SizedBox(width: socialColumnGap(context)),
        Expanded(
          flex: 100,
          child: stack([
            const Podium.example(),
            panel([
              section(context, 'Depois da rodada'),
              const Text(
                'Confira o ranking, reveja as respostas e leve as questões que errou para o caderno.',
              ),
              heading(context, Icons.refresh, 'Revanche'),
              const Text('A turma pode repetir os assuntos da rodada.'),
            ]),
          ]),
        ),
      ],
    );
  }
}
