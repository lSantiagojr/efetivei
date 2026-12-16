import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/app_panel.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/actions/actions.dart';
import '../domain/account.dart';

final accountProvider = Provider<Account?>((ref) => null);

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    return StreamBuilder<String?>(
      stream: account?.changes,
      initialData: account?.email,
      builder: (context, snapshot) => _AccountForm(
        key: ValueKey((account, snapshot.data)),
        account: account,
        currentEmail: snapshot.data,
      ),
    );
  }
}

class _AccountForm extends StatefulWidget {
  const _AccountForm({
    super.key,
    required this.account,
    required this.currentEmail,
  });
  final Account? account;
  final String? currentEmail;
  @override
  State<_AccountForm> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<_AccountForm> {
  final email = TextEditingController(), code = TextEditingController();
  bool busy = false, sent = false;
  String? info;
  @override
  void dispose() {
    email.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> submit(Account account, LoginStep step) async {
    if (busy) return;
    setState(() {
      busy = true;
      info = null;
    });
    final result = await loginAction(account)
        .run((step: step, email: email.text.trim(), code: code.text.trim()));
    if (!mounted) return;
    setState(() {
      busy = false;
      if (result is ActionFailure<bool>) {
        info = result.error is ValidationError
            ? 'Confira o e-mail e o código.'
            : 'Não foi possível concluir. Confira sua conexão e tente novamente.';
      } else {
        sent = step == LoginStep.send;
        code.clear();
        if (sent) info = 'Confira o código enviado ao seu e-mail.';
        if (step == LoginStep.logout) email.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    return Scaffold(
      appBar: AppBar(title: const Text('Minha conta')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Builder(
              builder: (context) {
                Widget button(String title, LoginStep step) => FilledButton(
                  onPressed: busy || account == null
                      ? null
                      : () => submit(account, step),
                  child: Text(title),
                );
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    RitmoTokens.pageInset,
                    12,
                    RitmoTokens.pageInset,
                    24,
                  ),
                  children: [
                    AppPanel(
                      margin: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.currentEmail != null)
                            _Identity(
                              name: account?.name,
                              email: widget.currentEmail!,
                              photoUrl: account?.photoUrl,
                            )
                          else
                            Text(
                              'Estude sem conta',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          const SizedBox(height: 12),
                          const Text(
                            'Seu progresso fica neste dispositivo. Entrar ou sair não transfere nem apaga seus estudos.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (account == null)
                      const Text(
                        'Esta versão está em modo local. O login ainda não está disponível.',
                      )
                    else if (widget.currentEmail != null)
                      button('Sair neste dispositivo', LoginStep.logout)
                    else ...[
                      if (!account.googleEnabled && !account.codeEnabled)
                        const Text(
                          'O login está em configuração. Você já pode estudar neste dispositivo.',
                        ),
                      if (account.googleEnabled)
                        button('Continuar com Google', LoginStep.google),
                      if (account.codeEnabled) ...[
                        if (account.googleEnabled) const SizedBox(height: 24),
                        TextField(
                          controller: email,
                          enabled: !busy && !sent,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'E-mail',
                          ),
                        ),
                        if (sent) ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: code,
                            enabled: !busy,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Código',
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        if (sent) ...[
                          button('Confirmar código', LoginStep.verify),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => setState(() {
                                    sent = false;
                                    code.clear();
                                    info = null;
                                  }),
                            child: const Text('Voltar ao e-mail'),
                          ),
                        ] else
                          button('Receber código', LoginStep.send),
                      ],
                    ],
                    if (busy) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                    ],
                    if (info != null) ...[
                      const SizedBox(height: 8),
                      Text(info!),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity({required this.name, required this.email, this.photoUrl});
  final String? name;
  final String email;
  final String? photoUrl;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final initial = (name ?? email).characters.first.toUpperCase();
    return Row(
      children: [
        CircleAvatar(
          radius: 28,
          foregroundImage: photoUrl == null ? null : NetworkImage(photoUrl!),
          child: Text(initial),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name ?? email, style: text.titleLarge),
              if (name != null) Text(email, style: text.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}
