import 'dart:convert';

import '../../catalog/domain/exam_catalog.dart';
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
List<ExamPaper> decodePapers(String json) {
  final root = jsonDecode(json);
  if (root is! Map) throw const FormatException('Arquivo de provas inválido.');
  final raw = root['provas'];
  if (raw == null) return const [];
  if (raw is! List) throw const FormatException('Lista de provas inválida.');
  final ids = <String>{};
  try {
    return [
      for (final paper in raw) _paper(paper as Map<String, dynamic>, ids),
    ];
  } on TypeError {
    throw const FormatException('Campos da prova incompatíveis.');
  }
}

ExamPaper _paper(Map<String, dynamic> row, Set<String> ids) {
  final id = row['id'] as String;
  if (id.trim().isEmpty || !ids.add(id)) {
    throw FormatException('Prova sem identificador ou repetida: $id');
  }
  final rawItems = row['itens'] as List;
  final rawBlocks = row['blocos'] as List;
  if (rawItems.isEmpty || rawBlocks.isEmpty) {
    throw FormatException('Prova vazia: $id');
  }

  final blockOf = List<int?>.filled(rawItems.length, null);
  final blocks = <MockBlock>[];
  for (final (b, item) in rawBlocks.indexed) {
    final from = item['de'] as int, to = item['ate'] as int;
    if (from < 1 || to < from || to > rawItems.length) {
      throw FormatException('Bloco fora da prova: $id');
    }
    for (var n = from; n <= to; n++) {
      if (blockOf[n - 1] != null) {
        throw FormatException('Blocos se sobrepõem: $id');
      }
      blockOf[n - 1] = b;
    }
    blocks.add(MockBlock(item['nome'] as String));
  }
  if (blockOf.contains(null)) {
    throw FormatException('Blocos não cobrem a prova: $id');
  }

  final items = <({String? questionId, int block, MockItem? annulled})>[];
  for (final (i, item) in rawItems.indexed) {
    if (item is! Map || item['numero'] != i + 1) {
      throw FormatException('Numeração com falha ou fora de ordem: $id');
    }
    final block = blockOf[i]!;
    if (item['anulada'] == true) {
      final prompt = item['enunciado'] as String?;
      final options = Map<String, String>.from(item['alternativas'] as Map);
      if (prompt == null || prompt.trim().isEmpty || options.isEmpty) {
        throw FormatException('Anulada sem enunciado ou alternativas: $id');
      }
      items.add((
        questionId: null,
        block: block,
        annulled: MockItem(
          subjectKey: item['materia'] as String? ?? 'anulada',
          block: block,
          content: {
            'prompt': prompt,
            'passage': item['texto'],
            'options': options,
            'figure': item['figura'],
          },
        ),
      ));
    } else {
      final question = item['questao'] as String?;
      if (question == null || question.isEmpty) {
        throw FormatException('Item ${i + 1} sem questão: $id');
      }
      items.add((questionId: question, block: block, annulled: null));
    }
  }

  return ExamPaper(
    id: id,
    title: row['titulo'] as String,
    agency: row['orgao'] as String,
    role: row['cargo'] as String,
    year: row['ano'] as int,
    board: row['banca'] as String,
    minutes: row['duracaoMin'] as int,
    source: row['fonte'] as String,
    essayTheme: row['redacao'] as String?,
    blocks: List.unmodifiable(blocks),
    items: List.unmodifiable(items),
  );
}

/// Nulo se alguma questão da prova não estiver no aparelho.
MockDraft? paperDraft(ExamPaper paper, PracticeSnapshot bank, {Goal? goal}) {
  final items = <MockItem>[];
  for (final item in paper.items) {
    if (item.annulled case final annulled?) {
      items.add(annulled);
      continue;
    }
    final question = bank.byId[item.questionId];
    if (question == null) return null;
    final answer = (jsonDecode(question.payload) as Map)['answer'];
    items.add(
      MockItem(
        subjectKey: question.subjectKey,
        block: item.block,
        questionId: question.id,
        expected: answer as String,
      ),
    );
  }
  final sameRole = goal == null || fold(goal.role ?? '') == fold(paper.role);
  return MockDraft(
    kind: MockKind.real,
    title: paper.title,
    minutes: paper.minutes,
    blocks: paper.blocks,
    items: items,
    sourceId: paper.id,
    goalId: goal?.id,
    notices: [
      if (!sameRole)
        'Esta prova é de outro cargo (${paper.role}): ela mede as matérias '
            'em comum com o seu objetivo.',
    ],
  );
}
