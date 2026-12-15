import '../../goal/domain/goal.dart';
import '../../questions/data/practice_store.dart';
import 'mock_exam.dart';

/// Prova real transcrita, completa e na ordem original.
final class ExamPaper {
  const ExamPaper({
    required this.id,
    required this.title,
    required this.agency,
    required this.role,
    required this.year,
    required this.board,
    required this.minutes,
    required this.source,
    required this.blocks,
    required this.items,
    this.essayTheme,
  });
  final String id, title, agency, role, board, source;
  final int year, minutes;
  final String? essayTheme;
  final List<MockBlock> blocks;

  /// Itens anulados já trazem o conteúdo; os demais só o [questionId].
  final List<({String? questionId, int block, MockItem? annulled})> items;
}

/// Lê `provas` de `assets/catalogo/provas.json`. Prova incompleta ou fora de
/// ordem lança [FormatException]: incompleta não pode se chamar real.
List<ExamPaper> decodePapers(String json) => throw UnimplementedError();

/// Nulo se alguma questão da prova não estiver no aparelho.
MockDraft? paperDraft(ExamPaper paper, PracticeSnapshot bank, {Goal? goal}) =>
    throw UnimplementedError();
