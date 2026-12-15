import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('o catálogo empacotado é válido e coerente', () async {
    final catalog = await loadExamCatalog();
    expect(catalog.exams, isNotEmpty);
    final areas = {for (final a in catalog.areas) a.id};
    final ids = <String>{};
    for (final exam in catalog.exams) {
      expect(ids.add(exam.id), isTrue, reason: 'id repetido: ${exam.id}');
      expect(areas, contains(exam.area), reason: exam.id);
      expect(exam.subjects, isNotEmpty, reason: exam.id);
      for (final s in exam.subjects) {
        expect(catalog.subject(s), isNotNull, reason: '${exam.id} → $s');
      }
    }
  });

  test('busca ignora acentos e maiúsculas', () {
    final catalog = ExamCatalog.fromJson({
      'areas': [
        {'id': 'a', 'nome': 'A'},
      ],
      'materias': <Object>[],
      'concursos': [
        {
          'id': 'x',
          'orgao': 'Polícia Federal',
          'cargo': 'Agente',
          'area': 'a',
          'materias': <Object>[],
        },
      ],
    });
    expect(catalog.search('policia agente'), hasLength(1));
    expect(catalog.search('POLÍCIA civil'), isEmpty);
    expect(fold('  Técnico   Judiciário! '), 'tecnico judiciario');
  });

  test('dados do edital são opcionais e ignoram valores inválidos', () {
    Map<String, Object> exam(String id, Map<String, Object> extra) => {
      'id': id,
      'orgao': 'Órgão',
      'cargo': 'Cargo',
      'area': 'a',
      'materias': <Object>[],
      ...extra,
    };
    final catalog = ExamCatalog.fromJson({
      'concursos': [
        exam('completo', {
          'questoes': {'pt': 20, 'inf': 10},
          'minimos': {'pt': 8},
          'minimoTotal': 40,
          'duracaoMin': 240,
        }),
        exam('ausente', {}),
        exam('invalido', {
          'questoes': {'pt': 'vinte', 'inf': 0, 'mat': -1, 'dir': 5},
          'minimos': [1],
          'minimoTotal': '40',
          'duracaoMin': 0,
        }),
      ],
    });

    final full = catalog.exam('completo')!;
    expect(full.questions, {'pt': 20, 'inf': 10});
    expect(full.minimums, {'pt': 8});
    expect(full.minimumTotal, 40);
    expect(full.durationMinutes, 240);
    for (final id in ['ausente', 'invalido']) {
      final other = catalog.exam(id)!;
      expect(other.minimums, isEmpty);
      expect(other.minimumTotal, isNull);
      expect(other.durationMinutes, isNull);
    }
    expect(catalog.exam('ausente')!.questions, isEmpty);
    expect(catalog.exam('invalido')!.questions, {'dir': 5});
    expect(catalog.exam('outro'), isNull);
  });
}
