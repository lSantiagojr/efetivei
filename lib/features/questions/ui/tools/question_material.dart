import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../../app/layout/breakpoints.dart';
import '../../../../app/theme/ritmo_tokens.dart';
import '../../../../app/widgets/app_dialog.dart';
import '../../../../app/widgets/app_panel.dart';
import '../../../materials/domain/material_actions.dart';
import '../widgets/desktop_question_layout.dart';
import '../../../../core/actions/actions.dart';
import '../../../materials/domain/material.dart';
import '../../../materials/ui/add_material_screen.dart';
import '../../../materials/ui/material_providers.dart';
import 'question_tools_controller.dart';

class QuestionMaterial extends ConsumerStatefulWidget {
  const QuestionMaterial({
    super.key,
    required this.controller,
    required this.active,
  });

  final QuestionToolsController controller;
  final bool active;

  @override
  ConsumerState<QuestionMaterial> createState() => _QuestionMaterialState();
}

class _QuestionMaterialState extends ConsumerState<QuestionMaterial> {
  final _overlay = OverlayPortalController();
  bool _wide = false;
  bool _busy = false;
  bool _showLibrary = false;
  MaterialActions? _actions;
  Stream<List<StudyMaterial>>? _materials;
  String? _error;

  Future<void> _load(
    Future<({String title, Uint8List bytes})?> Function() read,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final controller = widget.controller;
    try {
      final file = await read();
      if (file != null && mounted && identical(controller, widget.controller)) {
        final opened = await controller.openPdf(file.title, file.bytes);
        if (opened && mounted) setState(() => _showLibrary = false);
        if (!opened && mounted) {
          setState(() => _error = 'Não foi possível abrir o PDF.');
        }
      }
    } on Exception {
      if (mounted) {
        setState(
          () => _error = 'Não foi possível abrir o PDF. Tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _local() => _load(() async {
    final file = await AddMaterialScreen.pickPdf();
    if (file == null) return null;
    return (title: file.name, bytes: await file.readAsBytes());
  });

  Future<void> _library() => _load(() async {
    final actions = ref.read(materialActionsProvider);
    if (actions == null) {
      throw const MaterialProblem('Biblioteca indisponível');
    }
    final stream = actions.watch();
    if (!mounted) return null;
    final item = await showAppDialog<StudyMaterial>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Minha biblioteca'),
        content: SizedBox(
          width: 440,
          height: 320,
          child: StreamBuilder<List<StudyMaterial>>(
            stream: stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Não foi possível carregar a biblioteca.');
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = snapshot.data!;
              if (items.isEmpty) return const Text('Nenhum PDF adicionado.');
              return ListView(
                children: [
                  for (final item in items)
                    ListTile(
                      leading: const Icon(Icons.picture_as_pdf_outlined),
                      title: Text(item.title),
                      onTap: () => Navigator.of(context).pop(item),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (item == null) return null;
    final result = await actions.open.run(item.id);
    if (result case ActionSuccess<Uint8List>(:final value)) {
      return (title: item.title, bytes: value);
    }
    throw const MaterialProblem('Falha ao abrir material');
  });

  void _toggleWide() {
    final wide = !DesktopQuestionLayout.isMaterialWide(context);
    if (DesktopQuestionLayout.setMaterialWide(context, wide)) return;
    setState(() => _wide = !_wide);
    if (_wide) {
      _overlay.show();
    } else {
      _overlay.hide();
    }
  }

  @override
  void didUpdateWidget(covariant QuestionMaterial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) _wide = false;
  }

  Widget _reader(BuildContext context) {
    final controller = widget.controller;
    final document = controller.pdf;
    if (document == null) {
      return const Center(
        child: Text('Escolha um PDF do computador ou da biblioteca.'),
      );
    }
    return PdfViewer(
      document,
      key: GlobalObjectKey(document),
      initialPageNumber: controller.pdfPage,
      params: PdfViewerParams(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
        onPageChanged: (page) {
          if (identical(controller.pdf, document) && page != null) {
            controller.pdfPage = page;
          }
        },
        errorBannerBuilder: (_, _, _, _) =>
            const Center(child: Text('Não foi possível exibir o PDF.')),
      ),
    );
  }

  Widget _desktopLibrary(BuildContext context) {
    final actions = ref.watch(materialActionsProvider);
    if (_actions != actions) {
      _actions = actions;
      _materials = actions?.watch();
    }
    return StreamBuilder<List<StudyMaterial>>(
      stream: _materials,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Não foi possível carregar a biblioteca.'),
          );
        }
        if (actions != null && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snapshot.data ?? const <StudyMaterial>[];
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 48,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .primaryContainer,
                    child: Icon(
                      Icons.picture_as_pdf_outlined,
                      size: 54,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Seu material de apoio',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Abra um PDF para consultar enquanto responde.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }
        return ListView(
          children: [
            Text(
              'Minha biblioteca · ${items.length}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            for (final item in items)
              AppPanel(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 10),
                onTap: _busy
                    ? null
                    : () => _load(() async {
                        final result = await actions!.open.run(item.id);
                        if (result case ActionSuccess<Uint8List>(
                          :final value,
                        )) {
                          return (title: item.title, bytes: value);
                        }
                        throw const MaterialProblem('Falha ao abrir material');
                      }),
                child: Row(
                  children: [
                    const Icon(Icons.picture_as_pdf_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            item.driveId == null ? 'PDF local' : 'Meu Drive',
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _content(BuildContext context, {required bool expanded}) {
    final title = widget.controller.pdfTitle;
    final desktop = isDesktop(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RitmoTokens.spacingUnit,
      children: [
        Wrap(
          spacing: RitmoTokens.spacingUnit,
          children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _local,
              icon: const Icon(Icons.upload_file),
              label: const Text('Abrir PDF'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : desktop
                  ? () => setState(() => _showLibrary = !_showLibrary)
                  : _library,
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Biblioteca'),
            ),
            if (expanded || (isDesktop(context) && title != null))
              IconButton(
                tooltip: expanded ? 'Reduzir material' : 'Alargar material',
                onPressed: _toggleWide,
                icon: Icon(
                  expanded ? Icons.close_fullscreen : Icons.open_in_full,
                ),
              ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(semanticsLabel: 'Abrindo PDF'),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (title != null)
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        Expanded(
          child: desktop && (title == null || _showLibrary)
              ? _desktopLibrary(context)
              : _reader(context),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      // Nunca montar dois leitores do mesmo documento.
      if (!widget.active) return const SizedBox.shrink();
      return OverlayPortal(
        controller: _overlay,
        overlayChildBuilder: (context) {
          if (!_wide) return const SizedBox.shrink();
          final size = MediaQuery.sizeOf(context);
          return Positioned(
            top: 96,
            bottom: 16,
            right: RitmoTokens.sectionGap,
            width: math.min(size.width * .75, 1100),
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(RitmoTokens.panelRadius),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(RitmoTokens.columnGap),
                child: _content(context, expanded: true),
              ),
            ),
          );
        },
        child: _wide
            ? Center(
                child: TextButton(
                  onPressed: _toggleWide,
                  child: const Text('Reduzir material'),
                ),
              )
            : _content(
                context,
                expanded: DesktopQuestionLayout.isMaterialWide(context),
              ),
      );
    },
  );
}
