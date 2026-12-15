import 'dart:convert';

import '../../catalog/domain/exam_catalog.dart';

enum QuestionFormat { multipleChoice, trueFalse }

/// O identificador de assunto é sempre interpretado dentro da matéria.
typedef QuestionTag = ({String? subjectId, String? topic});

class BankQuestion {
  BankQuestion._(
    this.id,
    this.format,
    this.tag,
    this.prompt,
    this.passage,
    this.options,
    this.answer,
    this.explanation,
    this.source,
    this.style,
    this.profileBlocks,
  );

  final String id, prompt, answer, source;
  final String? passage, explanation, style;
  final QuestionTag tag;
  final QuestionFormat format;
  final Map<String, String> options;
  final Map<String, String> profileBlocks;

  factory BankQuestion._parse(Map<String, dynamic> row, ExamCatalog catalog) {
    final id = row['id'] as String;
    final format = switch (row['tipo']) {
      'multipla' => QuestionFormat.multipleChoice,
      'certo_errado' => QuestionFormat.trueFalse,
      _ => throw FormatException('Tipo inválido: $id'),
    };
    final options = Map<String, String>.from(row['alternativas'] as Map);
    final keys = (options.keys.toList()..sort()).join();
    final answer = row['gabarito'] as String;
    final prompt = row['enunciado'] as String;
    final valid = format == QuestionFormat.trueFalse
        ? keys == 'CE' && options['C'] == 'Certo' && options['E'] == 'Errado'
        : keys == 'ABCDE' || keys == 'ABCD';
    if (!valid ||
        !options.containsKey(answer) ||
        id.trim().isEmpty ||
        prompt.trim().isEmpty ||
        options.values.any((s) => s.trim().isEmpty) ||
        options.values.map((s) => s.trim()).toSet().length != options.length) {
      throw FormatException('Questão inválida: $id');
    }
    final raw = row['tag'] as Map;
    final subject = raw['materia'] as String?;
    final topic = raw['topico'] as String?;
    final known = subject == null ? null : catalog.subject(subject);
    if ((subject != null && known == null) ||
        (topic != null && !(known?.topics.contains(topic) ?? false)) ||
        (subject == 'esp' &&
            row['materia'] == 'esp' &&
            fold(row['disciplina'] as String) != 'espanhol')) {
      throw FormatException('Tag incompatível: $id');
    }
    final sources = row['fontes'] as List;
    final blocks = Map<String, String>.from(row['blocosPorPerfil'] ?? {});
    if (blocks.values.any((block) => block != 'P1' && block != 'P2')) {
      throw FormatException('Bloco inválido: $id');
    }
    return BankQuestion._(
      id,
      format,
      (subjectId: subject, topic: topic),
      prompt,
      row['texto'] as String?,
      Map.unmodifiable(options),
      answer,
      sources.isEmpty ? null : sources.first['comentario'] as String?,
      row['banca'] as String,
      row['estiloBanca'] as String?,
      Map.unmodifiable(blocks),
    );
  }
}

/// Catálogo de leitura. Não grava tentativas nem altera o objetivo do aluno.
class QuestionBank {
  QuestionBank._(this.questions);
  final List<BankQuestion> questions;

  factory QuestionBank.decode(String data, ExamCatalog catalog) {
    final root = jsonDecode(data);
    if (root is! Map ||
        root['formato'] != 'efetivei-banco/1' ||
        root['catalogo'] != catalog.version ||
        root['questoes'] is! List) {
      throw const FormatException('Banco ou versão do catálogo incompatível.');
    }
    final ids = <String>{};
    final parsed = <BankQuestion>[];
    for (final row in root['questoes'] as List) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('Item inválido.');
      }
      try {
        if (row['status'] == 'pendente' ||
            (row['pendencias'] as List?)?.isNotEmpty == true) {
          continue;
        }
        final item = BankQuestion._parse(row, catalog);
        if (!ids.add(item.id)) {
          throw FormatException('ID repetido: ${item.id}');
        }
        parsed.add(item);
      } on TypeError {
        throw const FormatException('Campos da questão incompatíveis.');
      }
    }
    return QuestionBank._(List.unmodifiable(parsed));
  }

  Iterable<BankQuestion> select(
    String subjectId, {
    String? topic,
    QuestionFormat? format,
    int? optionCount,
    String? profile,
    String? block,
  }) {
    if (block != null && profile == null) {
      throw ArgumentError('Informe o perfil para filtrar o bloco.');
    }
    final id = subjectId.startsWith('catalog:')
        ? subjectId.substring(8)
        : subjectId;
    return questions.where(
      (q) =>
          q.tag.subjectId == id &&
          (profile == null || q.profileBlocks.containsKey(profile)) &&
          (block == null || q.profileBlocks[profile] == block) &&
          (topic == null || q.tag.topic == topic) &&
          (format == null || q.format == format) &&
          (optionCount == null || q.options.length == optionCount),
    );
  }
}
