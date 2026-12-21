import '../../../app/widgets/app_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/layout/desktop_navigation.dart';
import '../../../app/layout/breakpoints.dart';

import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/option_tile.dart';
import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';
import '../domain/material.dart';
import '../domain/material_actions.dart';
import 'material_layout.dart';
import 'material_reader_screen.dart';
import 'material_transfer_card.dart';

class MaterialDetailScreen extends StatefulWidget {
  const MaterialDetailScreen({
    super.key,
    required this.actions,
    required this.initial,
    required this.friends,
  });
  final MaterialActions actions;
  final StudyMaterial initial;
  final MaterialFriends? friends;

  @override
  State<MaterialDetailScreen> createState() => _MaterialDetailScreenState();
}

class _MaterialDetailScreenState extends State<MaterialDetailScreen> {
  late var item = widget.initial;
  late final renameText = TextEditingController(text: item.title);
  late Future<Set<String>> sent = _loadSent();
  Future<List<MaterialFriend>>? friendList;
  bool busy = false, sharing = false;
  String? status;
  UploadCancellation? cancel;
  double progress = 0;
  final selected = <String>{};

  Future<Set<String>> _loadSent() =>
      item.linkManaged ? widget.actions.recipients(item.id) : Future.value({});

  @override
  void initState() {
    super.initState();
    friendList = widget.friends?.accepted();
  }

  @override
  void dispose() {
    cancel?.cancel();
    renameText.dispose();
    super.dispose();
  }

  Future<void> _run<T>(
    Future<ActionResult<T>> Function() run, {
    void Function(T)? success,
    bool sending = false,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      status = null;
      if (sending) {
        cancel = UploadCancellation();
        progress = 0;
      }
    });
    try {
      switch (await run()) {
        case ActionSuccess<T>(:final value):
          if (mounted) success?.call(value);
        case ActionFailure<T>(:final error):
          if (mounted) setState(() => status = (error as RuleError).message);
      }
    } on Exception catch (error) {
      if (mounted) setState(() => status = materialMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          cancel = null;
        });
      }
    }
  }

  MaterialTransfer get _transfer => (
    id: item.id,
    cancel: cancel ?? UploadCancellation(),
    progress: (value) {
      if (mounted) setState(() => progress = value);
    },
  );

  Future<void> _reload() async {
    final current = await widget.actions.item(item.id);
    if (!mounted) return;
    setState(() {
      item = current;
      sent = _loadSent();
    });
  }

  Future<void> _rename() async {
    renameText.text = item.title;
    final title = await showAppDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Renomear PDF'),
        content: TextField(
          controller: renameText,
          maxLength: MaterialActions.maxTitle,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Título do PDF'),
          onSubmitted: (value) => Navigator.pop(dialog, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, renameText.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (title == null || !mounted) return;
    await _run(() => widget.actions.rename.run((id: item.id, title: title)));
    if (mounted) await _reload();
  }

  Future<void> _delete() async {
    final remote = item.driveId != null || item.pendingId != null;
    final fromDrive = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Apagar material?'),
        content: Text(
          remote
              ? 'O PDF sai da biblioteca e os compartilhamentos são encerrados. Você pode manter a cópia no Drive.'
              : 'O PDF será apagado deste celular.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          if (remote)
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Manter no Drive'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, remote),
            child: Text(remote ? 'Enviar à lixeira do Drive' : 'Apagar PDF'),
          ),
        ],
      ),
    );
    if (fromDrive == null || !mounted) return;
    await _run(
      () => widget.actions.remove.run((id: item.id, fromDrive: fromDrive)),
      success: (_) => Navigator.pop(context),
    );
  }

  Future<void> _stop({MaterialFriend? friend}) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Parar de compartilhar?'),
        content: Text(
          friend == null
              ? 'O acesso pelo link será removido para todos.'
              : '${friend.name} deixa de receber o material no app. Se outras pessoas ainda tiverem acesso, o link continuará funcionando.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Parar de compartilhar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => widget.actions.unshare.run((id: item.id, friend: friend?.id)),
    );
    if (mounted) await _reload();
  }

  Widget _friendBadge(MaterialFriend friend) {
    final photo = Uri.tryParse(friend.photo ?? '');
    return CircleAvatar(
      radius: 18,
      foregroundImage: photo?.scheme == 'https'
          ? NetworkImage(photo.toString())
          : null,
      child: const Icon(Icons.person_outline, size: 18),
    );
  }

  Widget _access(Set<String> ids, List<MaterialFriend> friends) {
    final labels = friends.where((friend) => ids.contains(friend.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ids.isEmpty
              ? 'Nenhum amigo listado'
              : 'Compartilhado com ${ids.length}${ids.length == 1 ? ' amigo' : ' amigos'}',
        ),
        if (ids.length > labels.length)
          const Text('Alguns nomes estão indisponíveis.'),
        for (final friend in labels)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 48,
            leading: _friendBadge(friend),
            title: Text(friend.name),
            trailing: IconButton(
              tooltip: 'Retirar acesso de ${friend.name}',
              onPressed: busy ? null : () => _stop(friend: friend),
              icon: const Icon(Icons.person_remove_outlined),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final onDrive = item.driveId != null;
    final signedIn = widget.actions.ownerId != null;
    return PopScope(
      canPop: !busy,
      child: MaterialLayout(
        title: 'Material',
        desktopSplitAt: 2,
        status: status,
        children: [
          AppPanel(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  onDrive
                      ? Icons.cloud_outlined
                      : Icons.picture_as_pdf_outlined,
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(onDrive ? 'Meu Drive' : 'Só neste celular'),
              ],
            ),
          ),
          if (!sharing)
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => _run(
                      () => widget.actions.open.run(item.id),
                      success: (bytes) {
                        final reader = MaterialReaderScreen(
                          title: item.title,
                          id: item.id,
                          bytes: bytes,
                        );
                        if (isDesktop(context)) {
                          DesktopNavigation.push<void>(context, reader);
                          return;
                        }
                        Navigator.of(
                          context,
                        ).push<void>(MaterialPageRoute(builder: (_) => reader));
                      },
                    ),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Abrir PDF'),
            ),
          if (cancel != null)
            MaterialTransferCard(progress: progress, cancel: cancel!.cancel)
          else if (busy)
            const LinearProgressIndicator(
              semanticsLabel: 'Processando material',
            ),
          if (!onDrive && !sharing)
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      await _run(
                        () => widget.actions.move.run(_transfer),
                        sending: true,
                      );
                      if (mounted) await _reload();
                    },
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(
                item.pendingId == null
                    ? 'Mover para o Drive'
                    : 'Tentar envio de novo',
              ),
            ),
          if (!sharing)
            OutlinedButton.icon(
              onPressed: busy ? null : () => setState(() => sharing = true),
              icon: const Icon(Icons.people_outline),
              label: const Text('Compartilhar com amigos'),
            ),
          if (item.linkManaged)
            FutureBuilder<Set<String>>(
              future: sent,
              builder: (context, summary) => AppPanel(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (summary.hasError)
                      const Text('Não foi possível consultar quem tem acesso.')
                    else if (!summary.hasData)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Consultando compartilhamentos',
                      )
                    else
                      FutureBuilder<List<MaterialFriend>>(
                        future: friendList,
                        builder: (_, friends) =>
                            _access(summary.data!, friends.data ?? []),
                      ),
                    TextButton(
                      onPressed: busy ? null : () => _stop(),
                      child: const Text('Parar de compartilhar com todos'),
                    ),
                  ],
                ),
              ),
            ),
          if (sharing) ...[
            Text(
              'Escolha os amigos',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text(
              'O app envia o link apenas aos amigos escolhidos. Qualquer pessoa com o link pode ler o PDF.',
            ),
            const Text('Só compartilhe o que você pode distribuir.'),
            if (!onDrive) const Text('O PDF será movido para o seu Drive.'),
            if (!signedIn)
              const Text('Entre com o Google em Minha conta para compartilhar.')
            else if (friendList == null)
              const Text('A lista de amigos está indisponível.')
            else
              FutureBuilder<List<MaterialFriend>>(
                future: friendList,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(
                              () => friendList = widget.friends!.accepted(),
                            ),
                      child: const Text('Tentar carregar amigos de novo'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const LinearProgressIndicator(
                      semanticsLabel: 'Buscando amigos',
                    );
                  }
                  if (snapshot.data!.isEmpty) {
                    return const Text('Você ainda não tem amigos aceitos.');
                  }
                  return Column(
                    children: [
                      for (final friend in snapshot.data!) ...[
                        OptionTile(
                          leading: _friendBadge(friend),
                          state: selected.contains(friend.id)
                              ? OptionState.selected
                              : OptionState.neutral,
                          onTap: busy
                              ? null
                              : () => setState(() {
                                  if (!selected.add(friend.id)) {
                                    selected.remove(friend.id);
                                  }
                                }),
                          child: Text(friend.name),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  );
                },
              ),
            if (cancel == null)
              FilledButton(
                onPressed: busy || !signedIn || selected.isEmpty
                    ? null
                    : () async {
                        await _run(
                          () => widget.actions.share.run((
                            transfer: _transfer,
                            friends: {...selected},
                          )),
                          sending: !onDrive,
                          success: (_) => setState(() {
                            sharing = false;
                            selected.clear();
                            status = 'Material compartilhado.';
                          }),
                        );
                        if (mounted) await _reload();
                      },
                child: const Text('Enviar link'),
              ),
            TextButton(
              onPressed: busy ? null : () => setState(() => sharing = false),
              child: const Text('Voltar ao material'),
            ),
          ] else ...[
            TextButton(
              onPressed: busy ? null : _rename,
              child: const Text('Renomear'),
            ),
            TextButton(
              onPressed: busy ? null : _delete,
              child: const Text('Apagar material'),
            ),
          ],
        ],
      ),
    );
  }
}
