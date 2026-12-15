import 'dart:convert';

import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/mock/domain/exam_paper.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_builder_test.dart' show question;

Map<String, Object?> annulled(int n) => {
  'numero': n,
  'anulada': true,
  'enunciado': 'Anulada',
  'texto': null,
  'figura': null,
  'materia': 'mtm',
  'alternativas': {'A': 'x', 'B': 'y'},
};

Map<String, Object?> paper({
  List<Map<String, Object?>>? items,
  List<Map<String, Object?>>? blocks,
  String id = 'p1',
  String role = 'Psicopedagogo',
}) => {
  'id': id,
  'titulo': 'CETREDE 2024',
  'orgao': 'Prefeitura',
  'cargo': role,
  'ano': 2024,
  'banca': 'CETREDE',
  'duracaoMin': 240,
  'redacao': 'Tema',
  'fonte': 'url',
  'blocos':
      blocks ??
      [
        {'nome': 'Gerais', 'de': 1, 'ate': 2},
        {'nome': 'Específicos', 'de': 3, 'ate': 3},
      ],
  'itens':
      items ??
      [
        {'numero': 1, 'questao': 'q1'},
        annulled(2),
        {'numero': 3, 'questao': 'q3'},
      ],
};

String encode(List<Map<String, Object?>> papers) =>
    jsonEncode({'formato': 'efetivei-banco/1', 'provas': papers});

void main() {
  group('decodePapers', () {
    test('lê a prova completa na ordem original', () {
      final p = decodePapers(encode([paper()])).single;
      expect(p.id, 'p1');
      expect(p.minutes, 240);
      expect(p.essayTheme, 'Tema');
      expect(p.blocks.map((b) => b.name), ['Gerais', 'Específicos']);
      expect(p.items.map((i) => i.block), [0, 0, 1]);
      expect(p.items[1].annulled!.annulled, isTrue);
      expect(p.items[1].annulled!.content!['prompt'], 'Anulada');
      expect(p.items[0].questionId, 'q1');
    });

    test('JSON sem provas devolve lista vazia', () {
      expect(decodePapers('{"formato":"efetivei-banco/1"}'), isEmpty);
    });

    void rejects(String why, Map<String, Object?> bad) {
      test('recusa: $why', () {
        expect(
          () => decodePapers(encode([bad])),
          throwsA(isA<FormatException>()),
        );
      });
    }

    rejects(
      'número faltando',
      paper(
        items: [
          {'numero': 1, 'questao': 'q1'},
          {'numero': 3, 'questao': 'q3'},
        ],
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 2},
        ],
      ),
    );
    rejects(
      'número repetido',
      paper(
        items: [
          {'numero': 1, 'questao': 'q1'},
          {'numero': 1, 'questao': 'q2'},
        ],
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 2},
        ],
      ),
    );
    rejects(
      'fora de ordem',
      paper(
        items: [
          {'numero': 2, 'questao': 'q2'},
          {'numero': 1, 'questao': 'q1'},
        ],
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 2},
        ],
      ),
    );
    rejects(
      'item sem questão e sem anulada',
      paper(
        items: [
          {'numero': 1},
        ],
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 1},
        ],
      ),
    );
    rejects(
      'anulada sem alternativas',
      paper(
        items: [
          {...annulled(1), 'alternativas': <String, String>{}},
        ],
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 1},
        ],
      ),
    );
    rejects(
      'anulada sem enunciado',
      paper(
        items: [
          {...annulled(1), 'enunciado': ' '},
        ],
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 1},
        ],
      ),
    );
    rejects(
      'blocos que não cobrem todos os itens',
      paper(
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 2},
        ],
      ),
    );
    rejects(
      'blocos sobrepostos',
      paper(
        blocks: [
          {'nome': 'A', 'de': 1, 'ate': 2},
          {'nome': 'B', 'de': 2, 'ate': 3},
        ],
      ),
    );
    test('recusa ids de prova repetidos', () {
      expect(
        () => decodePapers(encode([paper(), paper()])),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('paperDraft', () {
    final snapshot = PracticeSnapshot([
      question('q1', 'pt'),
      question('q3', 'psicoped'),
    ], const []);
    final real = decodePapers(encode([paper()])).single;

    test('monta a prova real com gabarito do payload e sem mínimo', () {
      final d = paperDraft(real, snapshot)!;
      expect(d.kind, MockKind.real);
      expect(d.sourceId, 'p1');
      expect(d.title, 'CETREDE 2024');
      expect(d.minutes, 240);
      expect(d.items.map((i) => i.questionId), ['q1', null, 'q3']);
      expect(d.items[0].expected, 'B');
      expect(d.items[0].subjectKey, 'pt');
      expect(d.items[1].annulled, isTrue);
      expect(d.blocks.every((b) => b.minimum == null), isTrue);
      expect(d.notices, isEmpty);
    });

    test('questão ausente do aparelho devolve nulo', () {
      expect(
        paperDraft(real, PracticeSnapshot([question('q1', 'pt')], const [])),
        isNull,
      );
    });

    test('avisa quando o cargo não é o do objetivo', () {
      const other = Goal(exam: 'X', role: 'Professor');
      final d = paperDraft(real, snapshot, goal: other)!;
      expect(d.notices.single, contains('mede as matérias em comum'));
      const same = Goal(exam: 'X', role: 'psicopedagogo');
      expect(paperDraft(real, snapshot, goal: same)!.notices, isEmpty);
    });
  });
}
