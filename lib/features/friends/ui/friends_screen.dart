import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/social.dart';
import 'widgets/social_controls.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen(this.social, {super.key});
  final Social? social;
  @override
  State<FriendsScreen> createState() => _FriendsState();
}

class _FriendsState extends State<FriendsScreen> {
  String? code, error;
  List<Json> people = [];
  bool busy = false;
  final input = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.social != null) refresh();
  }

  Future<void> refresh([String? rpc, Json args = const {}]) async {
    if (busy) return;
    final api = widget.social!;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (rpc != null) {
        await api.send(rpc, args);
        if (!mounted) return;
        if (rpc == 'request_friend') {
          input.clear();
          inform(context, 'Pedido enviado');
          return;
        }
      }
      code = (await api.send('my_friend_code'))['code'];
      people = await api.friends();
    } on SocialError catch (e) {
      error = e.message;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> share() async {
    final uri = Uri(
      scheme: 'mailto',
      query:
          'body=${Uri.encodeComponent('Estude comigo no Efetivei! Meu código de amizade é $code.')}',
    );
    try {
      if (await launchUrl(uri)) return;
    } on Exception {
      /* Sem app de e-mail. */
    }
    if (mounted) {
      inform(context, 'Sem aplicativo de e-mail. Use Copiar código.');
    }
  }

  Widget person(Json p) {
    final id = p['id'],
        name = p['name'] ?? 'Estudante',
        accepted = p['status'] == 'accepted';
    return panel([
      Text(name, style: Theme.of(context).textTheme.titleMedium),
      if (!accepted)
        Wrap(
          spacing: 8,
          children: [
            for (final accept in [true, false])
              button(
                accept ? 'Aceitar' : 'Recusar',
                busy
                    ? null
                    : () => refresh('answer_friend', {
                        'user': id,
                        'accept': accept,
                      }),
              ),
          ],
        )
      else
        button(
          'Remover',
          busy
              ? null
              : () async {
                  if (await confirm(
                        context,
                        'Remover $name?',
                        'Os compartilhamentos entre vocês também serão removidos.',
                        'Confirmar',
                      ) &&
                      mounted) {
                    await refresh('remove_friend', {'user': id});
                  }
                },
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final pending = people.where(
          (p) => p['status'] == 'pending' && p['direction'] == 'incoming',
        ),
        friends = people.where((p) => p['status'] == 'accepted');
    return Scaffold(
      appBar: AppBar(title: const Text('Amigos')),
      body: page([
        if (widget.social == null)
          panel([
            heading(context, Icons.person_outline, 'Estude em grupo'),
            const Text('Entre com o Google pelo perfil para adicionar amigos.'),
          ])
        else ...[
          if (busy)
            const LinearProgressIndicator(semanticsLabel: 'Atualizando amigos'),
          if (error != null)
            panel([
              notice(error!),
              button('Tentar novamente', busy ? null : refresh),
            ]),
          if (code != null) ...[
            panel([
              heading(context, Icons.people_outline, 'Meu código'),
              SelectableText(
                code!,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  button('Copiar código', () => copyCode(context, code!)),
                  button('Enviar por e-mail', share),
                ],
              ),
            ], color: Theme.of(context).colorScheme.primaryContainer),
            panel([
              section(context, 'Adicionar amigo'),
              const Text('Código de 8 caracteres'),
              TextField(
                controller: input,
                maxLength: 8,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Código',
                  border: OutlineInputBorder(),
                ),
              ),
              button(
                'Enviar pedido',
                busy
                    ? null
                    : () {
                        final value = input.text.trim().toUpperCase();
                        if (!RegExp(r'^[A-Z0-9]{8}$').hasMatch(value) ||
                            value == code) {
                          inform(context, 'Confira o código do seu amigo.');
                          return;
                        }
                        refresh('request_friend', {'code': value});
                      },
                primary: true,
              ),
            ]),
            section(context, 'Pedidos recebidos'),
            if (pending.isEmpty) const Text('Nenhum pedido recebido.'),
            ...pending.map(person),
            const SizedBox(height: 20),
            section(context, 'Meus amigos'),
            if (friends.isEmpty) const Text('Você ainda não adicionou amigos.'),
            ...friends.map(person),
            button('Atualizar', busy ? null : refresh),
          ],
        ],
      ]),
    );
  }
}
