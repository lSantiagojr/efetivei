import 'package:flutter/services.dart';

import '../../catalog/data/catalog_asset.dart';
import '../../catalog/domain/exam_catalog.dart';
import '../../goal/domain/goal.dart';
import '../../questions/data/practice_store.dart';
import '../domain/exam_paper.dart';
import '../domain/mock_builder.dart';
import '../domain/mock_exam.dart';

/// Dependências da montagem, trocáveis nos testes.
class MockServices {
  const MockServices({
    this.build = buildMock,
    this.suggest = suggestMock,
    this.decode = decodePapers,
    this.paperToDraft = paperDraft,
    this.loadCatalog = loadExamCatalog,
    this.loadPapers = _loadPapers,
  });

  final MockDraft? Function({
    required MockKind kind,
    required Goal goal,
    required Map<String, List<String>> subjects,
    required PracticeSnapshot bank,
    required ExamCatalog catalog,
    required int seed,
    int? minutes,
  })
  build;
  final MockAdvice Function({
    required Goal goal,
    required Map<String, List<String>> subjects,
    required PracticeSnapshot bank,
    required List<MockSession> history,
    required DateTime today,
  })
  suggest;
  final List<ExamPaper> Function(String json) decode;
  final MockDraft? Function(ExamPaper, PracticeSnapshot, {Goal? goal})
  paperToDraft;
  final Future<ExamCatalog> Function([AssetBundle? bundle]) loadCatalog;
  final Future<String> Function() loadPapers;

  static Future<String> _loadPapers() => rootBundle.loadString(papersAsset);
}

/// Leitura tolerante: sem arquivo ou com arquivo inválido, não há prova real.
Future<List<ExamPaper>> readPapers(MockServices services) async {
  try {
    return services.decode(await services.loadPapers());
  } on Object {
    return const [];
  }
}
