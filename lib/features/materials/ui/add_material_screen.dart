import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/option_tile.dart';
import '../../../app/layout/breakpoints.dart';
import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';
import '../domain/material_actions.dart';
import 'material_layout.dart';
import 'material_transfer_card.dart';

class AddMaterialScreen extends StatefulWidget {
  const AddMaterialScreen({super.key, required this.actions, this.initialFile});
  final XFile? initialFile;
  final MaterialActions actions;

  static Future<XFile?> pickPdf() => openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'PDF',
        extensions: ['pdf'],
        mimeTypes: ['application/pdf'],
        uniformTypeIdentifiers: ['com.adobe.pdf'],
      ),
    ],
  );

  @override
  State<AddMaterialScreen> createState() => _AddMaterialScreenState();
}

class _AddMaterialScreenState extends State<AddMaterialScreen> {
  var busy = false;
  late var drive = widget.actions.authorization.connected;
  double progress = 0;
  String? status, id, fileName;
  UploadCancellation? cancel;
  XFile? selectedFile;

  @override
  void dispose() {
    cancel?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialFile case final file?) choose(file);
  }

  Future<void> choose([XFile? initialFile]) async {
    setState(() {
      busy = true;
      status = null;
    });
    try {
      final file = initialFile ?? await AddMaterialScreen.pickPdf();
      if (file == null || !mounted) return;
      final length = await file.length();
      if (length < 5 ||
          length > MaterialActions.maxSize ||
          String.fromCharCodes(
                await file.openRead(0, 5).expand((bytes) => bytes).toList(),
              ) !=
              '%PDF-') {
        throw const FormatException();
      }
      if (mounted) setState(() => selectedFile = file);
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          selectedFile = null;
          status = materialMessage(error);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      status = null;
    });
    try {
      if (id == null) {
        final file = selectedFile ?? await AddMaterialScreen.pickPdf();
        if (file == null || !mounted) return;
        if (await file.length() > MaterialActions.maxSize) {
          throw const FormatException();
        }
        final name = file.name
            .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '')
            .trim();
        final title = String.fromCharCodes(
          name.runes.take(MaterialActions.maxTitle),
        );
        final result = await widget.actions.add.run((
          title: title.isEmpty ? 'PDF' : title,
          bytes: await file.readAsBytes(),
        ));
        if (!mounted) return;
        if (result case ActionFailure<String>(:final error)) {
          setState(() => status = (error as RuleError).message);
          return;
        }
        id = (result as ActionSuccess<String>).value;
        fileName = file.name;
      }
      if (!drive) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final signal = UploadCancellation();
      setState(() {
        cancel = signal;
        progress = 0;
      });
      final result = await widget.actions.move.run((
        id: id!,
        cancel: signal,
        progress: (value) {
          if (mounted) setState(() => progress = value);
        },
      ));
      if (!mounted) return;
      if (result case ActionFailure(:final error)) {
        setState(
          () => status =
              '${(error as RuleError).message} A cópia local está na biblioteca.',
        );
      } else {
        Navigator.of(context).pop();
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

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: MaterialLayout(
      title: 'Adicionar PDF',
      desktopSplitAt: isDesktop(context) ? 3 : null,
      status: status,
      children: [
        Text('Onde guardar?', style: Theme.of(context).textTheme.titleLarge),
        OptionTile(
          leading: const Icon(Icons.cloud_outlined),
          state: drive ? OptionState.selected : OptionState.neutral,
          onTap: busy ? null : () => setState(() => drive = true),
          child: const Text('Meu Drive'),
        ),
        OptionTile(
          leading: const Icon(Icons.phone_android),
          state: !drive ? OptionState.selected : OptionState.neutral,
          onTap: busy ? null : () => setState(() => drive = false),
          child: const Text('Só neste celular'),
        ),
        if (isDesktop(context) && id == null) ...[
          if (selectedFile case final file?) Text(file.name),
          OutlinedButton.icon(
            onPressed: busy ? null : () => choose(),
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(
              selectedFile == null ? 'Escolher PDF' : 'Trocar arquivo',
            ),
          ),
        ],
        if (fileName != null) Text(fileName!),
        if (cancel != null)
          MaterialTransferCard(progress: progress, cancel: cancel!.cancel)
        else if (!isDesktop(context) || selectedFile != null || id != null)
          FilledButton.icon(
            onPressed: busy ? null : save,
            icon: const Icon(Icons.upload_file_outlined),
            label: Text(
              id == null
                  ? (isDesktop(context) ? 'Guardar PDF' : 'Escolher PDF')
                  : drive
                  ? 'Tentar de novo'
                  : 'Guardar neste celular',
            ),
          ),
        if (busy && cancel == null)
          const LinearProgressIndicator(semanticsLabel: 'Conferindo PDF'),
      ],
    ),
  );
}
