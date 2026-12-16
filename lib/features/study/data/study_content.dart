import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/catalog.dart';

const studyAsset = 'assets/catalogo/estudo.json';

/// Soma aos exemplos embutidos os cartões e temas do pacote.
Future<void> loadStudyContent([AssetBundle? bundle]) async =>
    addStudyContent(await (bundle ?? rootBundle).loadString(studyAsset));

/// Repetir a chamada não duplica: cartão conta pela frente, tema pelo título.
void addStudyContent(String raw) {
  final root = jsonDecode(raw);
  if (root is! Map || root['formato'] != 'efetivei-estudo/1') {
    throw const FormatException('Pacote de estudo incompatível.');
  }
  for (final (key, field, id) in const [
    ('FLASH', 'cartoes', 'f'),
    ('TEMAS', 'temas', 't'),
  ]) {
    final known = {for (final item in entries(key)) item[id]};
    (catalog[key] as List).addAll([
      for (final item in (root[field] as List).cast<Map<String, dynamic>>())
        if (known.add(item[id])) item,
    ]);
  }
}
