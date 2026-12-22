import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';
import '../../../app/layout/desktop_split.dart';
import '../../study/ui/screens.dart'
    show DesktopProfilePanel, DesktopStudyShortcuts, StudyScope;
import '../../goal/ui/goal_scope.dart';
import '../../../app/widgets/app_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/app_panel.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';
import '../../materials/domain/material_actions.dart';
import '../../materials/ui/material_providers.dart';
import '../../sync/domain/sync_controller.dart';
import '../../sync/ui/sync_panel.dart';
import '../domain/account.dart';
import '../domain/managed_account.dart';

export '../../materials/ui/materials_screen.dart' show MaterialsScreen;

final accountProvider = Provider<Account?>((ref) => null);

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final materials = ref.watch(materialActionsProvider);
    final sync = ref.watch(syncProvider);
    return StreamBuilder<String?>(
      stream: account?.changes,
      initialData: account?.email,
      builder: (context, snapshot) => _AccountForm(
        key: ValueKey((account, snapshot.data)),
        account: account,
        currentEmail: snapshot.data,
        materials: materials,
        sync: sync,
      ),
    );
  }
}

class _AccountForm extends StatefulWidget {
  const _AccountForm({
    super.key,
    required this.account,
    required this.currentEmail,
    required this.materials,
    required this.sync,
  });
  final Account? account;
  final String? currentEmail;
  final MaterialActions? materials;
  final SyncController? sync;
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
    if (step == LoginStep.logout) {
      await widget.sync?.automatic(afterPending: true);
      if (!mounted) return;
    }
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

  Future<void> _drive(DriveAuthorization drive) async {
    final connected = drive.connected;
    setState(() {
      busy = true;
      info = null;
    });
    String message;
    try {
      if (connected) {
        await drive.disconnect();
        message = 'Drive desconectado.';
      } else {
        await drive.connect();
        message = 'Drive conectado.';
      }
    } on Exception catch (error) {
      message = error is DriveFailure && error.issue == DriveIssue.canceled
          ? 'Conexão cancelada.'
          : materialMessage(error);
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      info = message;
    });
  }

  Future<void> _delete(ManagedAccount account) async {
    final user = account.socialUserId;
    final materials = widget.materials;
    if (user == null || materials == null) return;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Excluir conta?'),
        content: const Text(
          'Seu perfil, amizades e compartilhamentos serão excluídos do Efetivei. Seus estudos locais e arquivos do Drive serão mantidos. Vamos tentar revogar os links públicos antes de excluir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Excluir minha conta'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || busy || account.socialUserId != user) {
      return;
    }
    setState(() {
      busy = true;
      info = null;
    });
    var result = await deleteAccountAction(account, materials).run(true);
    if (result
        case ActionFailure<bool>(
          error: RuleError(code: MaterialActions.publicLinks),
        )
        when mounted) {
      final proceed = await showAppDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: const Text('Links públicos podem continuar ativos'),
          content: const Text(
            'Alguns links do Drive podem continuar acessíveis. Você pode cancelar para tentar revogá-los novamente ou excluir a conta mesmo assim.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Excluir mesmo assim'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (proceed != true || account.socialUserId != user) {
        setState(() => busy = false);
        return;
      }
      result = await deleteAccountAction(
        account,
        materials,
        allowPublicLinks: true,
      ).run(true);
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      info = result is ActionSuccess<bool> ? 'Conta excluída.' : 'Não foi possível excluir a conta. Confira a conexão e tente novamente.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final managed = account is ManagedAccount
        ? account as ManagedAccount
        : null;
    return Scaffold(
      appBar: isDesktop(context)
          ? null
          : AppBar(title: const Text('Minha conta')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isDesktop(context) ? double.infinity : 480,
            ),
            child: Builder(
              builder: (context) {
                Widget button(String title, LoginStep step) => FilledButton(
                  onPressed: busy || account == null
                      ? null
                      : () => submit(account, step),
                  child: Text(title),
                );
                final children = <Widget>[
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
                        Text(
                          widget.sync == null
                              ? 'Seu progresso fica neste dispositivo.'
                              : 'Seus estudos ficam neste dispositivo. Você pode ativar a sincronização com seu Drive.',
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: isDesktop(context) ? 10 : 24),
                  if ((!isDesktop(context) || widget.currentEmail != null) &&
                      widget.sync != null) ...[
                    SyncPanel(widget.sync!, disabled: busy),
                    SizedBox(height: isDesktop(context) ? 10 : 24),
                  ],
                  if (account == null)
                    const Text(
                      'Esta versão está em modo local. O login ainda não está disponível.',
                    )
                  else if (widget.currentEmail != null) ...[
                    if (managed?.socialUserId != null) ...[
                      AppPanel(
                        margin: EdgeInsets.zero,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Google Drive',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              managed!.driveAuthorization.connected
                                  ? 'Conectado para guardar PDFs.'
                                  : 'Guarde seus PDFs na pasta Efetivei do seu Drive.',
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: busy
                                  ? null
                                  : () => _drive(managed.driveAuthorization),
                              child: Text(
                                managed.driveAuthorization.connected
                                    ? 'Desconectar Drive'
                                    : 'Conectar Drive',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => submit(account, LoginStep.logout),
                        child: const Text('Sair neste dispositivo'),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => _delete(managed),
                        child: const Text('Excluir conta'),
                      ),
                    ] else
                      button('Sair neste dispositivo', LoginStep.logout),
                  ] else ...[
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
                        decoration: const InputDecoration(labelText: 'E-mail'),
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
                    Semantics(liveRegion: true, child: Text(info!)),
                  ],
                ];
                if (isDesktop(context)) {
                  final profile =
                      context
                              .dependOnInheritedWidgetOfExactType<
                                StudyScope
                              >() !=
                          null &&
                      context.dependOnInheritedWidgetOfExactType<GoalScope>() !=
                          null;
                  return DesktopPage(
                    title: 'Minha conta',
                    body: ListView(
                      children: [
                        DesktopSplit(
                          leading: !profile
                              ? children.first
                              : const DesktopProfilePanel(),
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: !profile
                                ? children.skip(1).toList()
                                : [
                                    ...children,
                                    const SizedBox(height: 10),
                                    const DesktopStudyShortcuts(),
                                  ],
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    RitmoTokens.pageInset,
                    12,
                    RitmoTokens.pageInset,
                    24,
                  ),
                  children: children,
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

/// Página dos ajustes acessada pelo perfil no desktop.
class AccountDesktopPage extends StatelessWidget {
  const AccountDesktopPage({
    super.key,
    required this.title,
    required this.builder,
    required this.side,
  });
  final String title;
  final WidgetBuilder builder, side;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: DesktopPage(
      title: title,
      body: ListView(
        children: [
          DesktopSplit(
            leading: Builder(builder: builder),
            trailing: Builder(builder: side),
          ),
        ],
      ),
    ),
  );
}
