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
}
