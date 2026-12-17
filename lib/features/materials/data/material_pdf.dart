import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

Future<void> inspectMaterialPdf(Uint8List bytes) async {
  await pdfrxFlutterInitialize();
  try {
    final document = await PdfDocument.openData(
      bytes,
      useProgressiveLoading: false,
    );
    try {
      if (document.pages.isEmpty) throw const FormatException();
    } finally {
      await document.dispose();
    }
  } on Exception {
    throw const FormatException('PDF inválido ou protegido.');
  }
}
