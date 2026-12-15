import 'package:flutter/services.dart';

import '../../catalog/domain/exam_catalog.dart';
import '../domain/question_bank.dart';

const authoredAsset = 'assets/catalogo/autorais.json';

Future<QuestionBank> loadAuthoredQuestions(
  ExamCatalog catalog, [
  AssetBundle? bundle,
]) async {
  final raw = await (bundle ?? rootBundle).loadString(authoredAsset);
  return QuestionBank.decode(raw, catalog);
}
