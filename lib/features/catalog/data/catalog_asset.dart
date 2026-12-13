import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/exam_catalog.dart';

const catalogAsset = 'assets/catalogo/catalogo.json';

/// Lê o catálogo empacotado no app. Se o arquivo faltar ou estiver
/// corrompido, devolve um catálogo vazio: o app segue no modo manual.
Future<ExamCatalog> loadExamCatalog([AssetBundle? bundle]) async {
  try {
    final raw = await (bundle ?? rootBundle).loadString(catalogAsset);
    return ExamCatalog.fromJson(jsonDecode(raw) as Map<String, Object?>);
  } on Object {
    return ExamCatalog.empty;
  }
}
