import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

class MaterialReaderScreen extends StatelessWidget {
  const MaterialReaderScreen({
    super.key,
    required this.title,
    required this.id,
    required this.bytes,
  });
  final String title, id;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: isDesktop(context)
        ? null
        : AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
    body: isDesktop(context)
        ? DesktopPage(title: title, body: _reader(context))
        : SafeArea(child: _reader(context)),
  );

  Widget _reader(BuildContext context) => Semantics(
    label: 'Documento PDF',
    child: PdfViewer.data(
      bytes,
      sourceName: id,
      params: PdfViewerParams(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
        errorBannerBuilder: (_, _, _, _) =>
            const Center(child: Text('Não foi possível exibir o PDF.')),
      ),
    ),
  );
}
