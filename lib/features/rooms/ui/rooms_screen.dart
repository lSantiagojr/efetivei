import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../friends/domain/social.dart';
import '../../friends/ui/friends_screen.dart';
import 'controls.dart';
import '../../study/domain/session.dart';
import '../domain/social_connection.dart';
import 'create_screen.dart';
import 'room_summary.dart';
import 'room_invite_art.dart';
import 'round_screen.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen(this.api, this.session, this.connection, {super.key});
  final Social api;
  final Session session;
  final SocialConnection connection;

  @override
  State<RoomsScreen> createState() => _HubState();
}

class _HubState extends State<RoomsScreen> {
  List<Json>? rooms;
  String? error;
  bool busy = false, inside = false;
  final code = TextEditingController();
  Timer? poll;
  int pending = 0;
  @override
  void initState() {
    super.initState();
    reload();
    poll = Timer.periodic(const Duration(seconds: 10), (_) {
      if (TickerMode.valuesOf(context).enabled && !inside && !busy) {
        reload();
      }
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    code.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    if (busy) return;
    busy = true;
    try {
      final list = await widget.api.rooms();
      if (!mounted) return;
      rooms = list;
      error = null;
      final current = widget.connection.resume;
      if (current != null) {
        widget.connection.resume = null;
        unawaited(open(current));
      }
      final people = await widget.api.friends();
      pending = people
          .where(
            (p) => p['status'] == 'pending' && p['direction'] == 'incoming',
          )
          .length;
    } on SocialError catch (e) {
      error = e.message;
    } finally {
      busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> open(String id) async {
    if (inside) return;
    inside = true;
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => RoundScreen(widget.api, widget.session, id),
      ),
    );
    inside = false;
    if (mounted) await reload();
  }

  Future<void> join(String input) async {
    if (inside) return;
    final value = input.trim().toUpperCase();
    if (value.length != 6) {
      inform(context, 'Use os 6 caracteres da sala.');
      return;
    }
    inside = true;
    try {
      final result = await widget.api.send('join_room', {'code': value});
      if (!mounted) return;
      code.clear();
      inside = false;
      await open(result['id']);
    } on SocialError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      inside = false;
    }
  }

  Future<void> create() async {
    inside = true;
    final id = await showScreen<String>(
      context,
      CreateScreen(widget.api, widget.session),
    );
    inside = false;
    if (mounted && id != null) await open(id);
  }

  @override
  Widget build(BuildContext context) {
    final list = rooms ?? [];
    if (error == Social.offline) {
      return socialDesktop(context)
          ? socialDesktopPage(
              context,
              'Salas',
              [
                notice('Sem rede. Conecte-se para acessar suas salas.'),
                button('Reconectar', reload),
              ],
              [],
              back: false,
            )
          : page([
              notice('Sem rede. Conecte-se para acessar suas salas.'),
              button('Reconectar', reload),
            ]);
    }
    final desktop = socialDesktop(context);
    final firstRoom = rooms != null && list.isEmpty && error == null;
    final friendsLabel = pending == 1
        ? 'Amigos · 1 pedido'
        : pending > 1
        ? 'Amigos · $pending pedidos'
        : 'Amigos';
    Future<void> openFriends() async {
      await showScreen<void>(context, FriendsScreen(widget.api));
      if (mounted) await reload();
    }

    final introduction = <Widget>[
      panel([
        heading(
          context,
          Icons.landscape_outlined,
          desktop && firstRoom ? 'Sua primeira sala' : 'Estudem juntos',
        ),
        if (desktop && firstRoom)
          const Text(
            'Crie uma rodada ou peça a um amigo o código de seis caracteres.',
          ),
        if (desktop && !firstRoom)
          const Row(
            children: [
              RoomInviteArt(),
              SizedBox(width: 12),
              Expanded(
                child: Text('Façam a prova no seu ritmo ou avancem juntos.'),
              ),
            ],
          ),
        button('Criar sala', create, primary: true),
        const Text('Já recebeu um código?'),
        TextField(
          controller: code,
          textCapitalization: TextCapitalization.characters,
          onSubmitted: join,
          decoration: InputDecoration(
            labelText: 'Código',
            border: const OutlineInputBorder(),
            suffixIcon: desktop
                ? null
                : IconButton(
                    tooltip: 'Entrar na sala',
                    onPressed: () => join(code.text),
                    icon: const Icon(Icons.arrow_forward),
                  ),
          ),
        ),
        if (desktop) button('Entrar na sala', () => join(code.text)),
      ], color: Theme.of(context).colorScheme.primaryContainer),
      if (!desktop || !firstRoom) button(friendsLabel, openFriends),
      if (error != null) ...[
        notice(error!),
        button('Tentar novamente', reload),
      ],
      if (rooms == null && error == null)
        const LinearProgressIndicator(semanticsLabel: 'Buscando salas'),
    ];
    List<Widget> groupWidgets(String group) => [
      if (!desktop) const SizedBox(height: 20),
      section(context, group),
      if (!desktop) const SizedBox(height: 10),
      if (!list.any((r) => category(r) == group))
        Text(switch (group) {
          'Convites' => 'Nenhum convite pendente.',
          'Resultados' => 'Nenhuma rodada concluída.',
          _ => 'Você ainda não entrou em uma sala.',
        }),
      for (final r in list.where((r) => category(r) == group))
        panel([
          heading(
            context,
            group == 'Resultados' ? Icons.flag_outlined : Icons.people_outline,
            r['name'],
          ),
          Text(
            '${r['visibility'] == 'open' ? 'Normal' : 'Anônima'} · ${paceName(r['pace'])}',
          ),
          if (r['summary'] case final Json summary) RoomSummary(summary),
          if (r['starts_at'] != null)
            Text(whenLabel(DateTime.parse(r['starts_at']).toLocal())),
          button(switch (group) {
            'Convites' => 'Aceitar convite',
            'Resultados' => 'Ver resultado',
            _ => r['phase'] == 'lobby' ? 'Abrir sala' : 'Continuar rodada',
          }, () => group == 'Convites' ? join(r['code']) : open(r['id'])),
        ]),
    ];
    final groups = ['Convites', 'Minhas salas', 'Resultados'];
    if (desktop && firstRoom) {
      return socialDesktopPage(
        context,
        'Salas',
        [
          ...introduction,
          panel([
            section(context, 'Resultados'),
            const Text(
              'Após a primeira rodada, confira o pódio e reveja as questões.',
            ),
            button('Atualizar salas', reload),
          ]),
        ],
        [
          panel([
            heading(context, Icons.people_outline, 'Convide a turma'),
            const Text(
              'Até nove convidados. Adicione seus amigos pelo código.',
            ),
            button(friendsLabel, openFriends),
          ]),
          panel([
            section(context, 'Dois jeitos de jogar'),
            heading(context, Icons.timer_outlined, 'Prova com tempo total'),
            const Text('Cada pessoa usa o tempo como quiser.'),
            heading(context, Icons.groups_outlined, 'Anfitrião conduz'),
            const Text('A turma avança junto, sem relógio.'),
          ]),
        ],
        back: false,
        subtitle: 'Até 10 pessoas por sala',
      );
    }
    if (desktop) {
      return socialDesktopPage(
        context,
        'Salas',
        [...introduction, panel(groupWidgets(groups.first))],
        [
          for (final group in groups.skip(1)) panel(groupWidgets(group)),
          button('Atualizar salas', reload),
        ],
        back: false,
        subtitle: 'Até 10 pessoas por sala',
      );
    }
    return page([
      section(context, 'Salas'),
      const SizedBox(height: 14),
      ...introduction,
      for (final group in groups) ...groupWidgets(group),
      button('Atualizar salas', reload),
    ]);
  }

  String category(Json room) => room['phase'] == 'done'
      ? 'Resultados'
      : room['invited_by'] != null
      ? 'Convites'
      : 'Minhas salas';
}
