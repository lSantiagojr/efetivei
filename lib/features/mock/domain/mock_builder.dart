import '../../catalog/domain/exam_catalog.dart';
import '../../goal/domain/goal.dart';
import '../../questions/data/practice_store.dart';
import 'mock_exam.dart';

/// Monta um simulado do app com as questões do aparelho. A mesma [seed] gera a
/// mesma prova. Devolve nulo quando não há nenhuma questão das matérias.
///
/// [subjects] liga a matéria do objetivo às do banco (`bankSubjects`).
/// [minutes] é o tempo disponível; nulo usa a duração do tipo.
MockDraft? buildMock({
  required MockKind kind,
  required Goal goal,
  required Map<String, List<String>> subjects,
  required PracticeSnapshot bank,
  required ExamCatalog catalog,
  required int seed,
  int? minutes,
}) => throw UnimplementedError();

typedef MockAdvice = ({MockKind kind, String reason});

/// Tipo de simulado mais útil agora, com o motivo em uma frase.
MockAdvice suggestMock({
  required Goal goal,
  required Map<String, List<String>> subjects,
  required PracticeSnapshot bank,
  required List<MockSession> history,
  required DateTime today,
}) => throw UnimplementedError();
