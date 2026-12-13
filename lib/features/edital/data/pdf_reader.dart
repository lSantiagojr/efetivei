import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../domain/notice.dart';

Future<List<String>> readPages(
  Uint8List bytes,
  void Function(int, int) progress,
) async {
  if (bytes.length > 20 * 1024 * 1024) {
    throw const PdfProblem('Escolha um PDF de até 20 MB.');
  }
  await pdfrxFlutterInitialize();
  final document = await PdfDocument.openData(bytes);
  try {
    final pages = document.pages;
    if (pages.isEmpty || pages.length > 300) {
      throw const PdfProblem('Escolha um PDF de 1 a 300 páginas.');
    }
    final result = <String>[];
    for (final (index, page) in pages.indexed) {
      progress(index + 1, pages.length);
      final raw = await page.loadText();
      result.add(raw?.fullText ?? '');
      await Future<void>.delayed(Duration.zero);
    }
    return result;
  } finally {
    await document.dispose();
  }
}
