import 'package:material_ui/material_ui.dart';

import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_navigation.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../../app/widgets/option_tile.dart';
import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';
import '../domain/material.dart';
import '../domain/material_actions.dart';
import 'material_layout.dart';
import 'material_reader_screen.dart';

class SharedMaterialsScreen extends StatefulWidget {
  const SharedMaterialsScreen({super.key, required this.actions});
  final MaterialActions actions;

  @override
  State<SharedMaterialsScreen> createState() => _SharedMaterialsScreenState();
}

class _SharedMaterialsScreenState extends State<SharedMaterialsScreen> {
  late Future<List<SharedMaterial>> items = widget.actions.received();
  String? status;
  bool opening = false;

  Future<void> _open(SharedMaterial item) async {
    setState(() {
      opening = true;
      status = null;
    });
    final result = await widget.actions.openShared.run(item);
    if (!mounted) return;
    setState(() => opening = false);
    switch (result) {
      case ActionSuccess(:final value):
        final reader = MaterialReaderScreen(
          title: item.title,
          id: item.id,
          bytes: value,
        );
        if (isDesktop(context)) {
          await DesktopNavigation.push<void>(context, reader);
        } else {
          await Navigator.of(context)
              .push<void>(MaterialPageRoute(builder: (_) => reader));
        }
      case ActionFailure(:final error):
        setState(() => status = (error as RuleError).message);
    }
  }

  Future<void> _external(SharedMaterial shown) async {
    if (opening) return;
    setState(() {
      opening = true;
      status = null;
    });
    try {
      final current = (await widget.actions.received()).where(
        (item) => item.id == shown.id,
      );
      if (current.isEmpty ||
          DriveClient.sharedFileId(current.first.link) == null) {
        throw const DriveFailure(DriveIssue.missing);
      }
      if (!mounted) return;
      if (!await launchUrl(
        current.first.link,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      )) {
        throw const MaterialProblem('Não foi possível abrir o link no Drive.');
      }
    } on Exception catch (error) {
      if (mounted) setState(() => status = materialMessage(error));
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.actions.ownerId == null) {
      return const MaterialLayout(
        title: 'Compartilhados comigo',
        children: [
          Text('Entre com o Google em Minha conta para ver os PDFs recebidos.'),
        ],
      );
    }
    return FutureBuilder<List<SharedMaterial>>(
      future: items,
      builder: (context, snapshot) => MaterialLayout(
        title: 'Compartilhados comigo',
        status: status,
        children: [
          if (opening)
            const LinearProgressIndicator(semanticsLabel: 'Abrindo material'),
          if (snapshot.connectionState != ConnectionState.done)
            const LinearProgressIndicator(
              semanticsLabel: 'Buscando materiais recebidos',
            )
          else if (snapshot.hasError) ...[
            Text(materialMessage(snapshot.error!)),
            FilledButton(
              onPressed: () =>
                  setState(() => items = widget.actions.received()),
              child: const Text('Tentar novamente'),
            ),
          ] else if (snapshot.data!.isEmpty)
            const Text('Nenhum PDF compartilhado com você.')
          else ...[
            for (final item in snapshot.data!)
              Row(
                children: [
                  Expanded(
                    child: OptionTile(
                      leading: const Icon(Icons.picture_as_pdf_outlined),
                      onTap: opening ? null : () => _open(item),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text('De ${item.owner.name}'),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: opening ? null : () => _external(item),
                    tooltip: 'Abrir ${item.title} no Drive',
                    icon: const Icon(Icons.open_in_new),
                  ),
                ],
              ),
            TextButton(
              onPressed: opening
                  ? null
                  : () => setState(() {
                      items = widget.actions.received();
                      status = null;
                    }),
              child: const Text('Atualizar lista'),
            ),
          ],
        ],
      ),
    );
  }
}
