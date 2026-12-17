import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../friends/domain/social.dart';
import '../../friends/ui/friends_screen.dart';
import '../../friends/ui/widgets/social_controls.dart';
import '../../study/domain/session.dart';
import '../domain/social_connection.dart';
import 'create_screen.dart';
import 'round_screen.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen(
    this.api,
    this.session,
    this.connection,
    this.local, {
    super.key,
  });
  final Social api;
  final Session session;
  final SocialConnection connection;
  final Widget local;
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
    await showScreen<void>(
      context,
      RoundScreen(widget.api, widget.session, id),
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
      return Column(
        children: [
          SafeArea(
            bottom: false,
            child: button('Sem rede · Reconectar', reload),
          ),
          Expanded(child: widget.local),
        ],
      );
    }
    return page([
      section(context, 'Salas'),
      const SizedBox(height: 14),
      panel([
        heading(context, Icons.landscape_outlined, 'Estudem juntos'),
        button('Criar sala', create, primary: true),
        const Text('Já recebeu um código?'),
        TextField(
          controller: code,
          textCapitalization: TextCapitalization.characters,
          onSubmitted: join,
          decoration: InputDecoration(
            labelText: 'Código',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: 'Entrar na sala',
              onPressed: () => join(code.text),
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
      ], color: Theme.of(context).colorScheme.primaryContainer),
      button(pending > 0 ? 'Amigos · $pending pedidos' : 'Amigos', () async {
        await showScreen<void>(context, FriendsScreen(widget.api));
        if (mounted) await reload();
      }),
      if (error != null) ...[
        notice(error!),
        button('Tentar novamente', reload),
      ],
      if (rooms == null && error == null)
        const LinearProgressIndicator(semanticsLabel: 'Buscando salas'),
      for (final group in ['Convites', 'Minhas salas', 'Resultados']) ...[
        const SizedBox(height: 20),
        section(context, group),
        const SizedBox(height: 10),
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
              group == 'Resultados'
                  ? Icons.flag_outlined
                  : Icons.people_outline,
              r['name'],
            ),
            Text(
              '${r['visibility'] == 'open' ? 'Normal' : 'Anônima'} · ${paceName(r['pace'])}',
            ),
            if (r['starts_at'] != null)
              Text(whenLabel(DateTime.parse(r['starts_at']).toLocal())),
            button(switch (group) {
              'Convites' => 'Aceitar convite',
              'Resultados' => 'Ver resultado',
              _ => r['phase'] == 'lobby' ? 'Abrir sala' : 'Continuar rodada',
            }, () => group == 'Convites' ? join(r['code']) : open(r['id'])),
          ]),
      ],
      button('Atualizar salas', reload),
      const SizedBox(height: 12),
      button(
        'Salas deste aparelho',
        () => showScreen<void>(
          context,
          Scaffold(appBar: AppBar(), body: widget.local),
        ),
      ),
    ]);
  }

  String category(Json room) => room['phase'] == 'done'
      ? 'Resultados'
      : room['invited_by'] != null
      ? 'Convites'
      : 'Minhas salas';
}
