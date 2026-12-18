import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _algebra = RegExp(
  r'\bequaç(?:ão|ões)\b|\bfator(?:ar|e|ação)\b|'
  r'(?:^|[^a-z])(?:\d+\s*)?[xyz]\s*(?:²|\^\s*2)',
  caseSensitive: false,
);
final _percent = RegExp(r'\d\s*%|\b(?:porcentagem|percentual)\b');
final _calculation = RegExp(
  r'\b(?:calcul\w+|determine|quant[oa]s?|'
  r'qual\s+(?:é\s+)?[oa]\s+(?:valor|total|percentual|porcentagem))\b',
);
final _mathDiscipline = RegExp(
  r'^(?:matemática|raciocínio)\b',
  caseSensitive: false,
);
const _mathSubjects = {'mtm', 'mat', 'matematica', 'matematica_financeira'};

// Enunciados revisados que cobram conhecimento da disciplina de origem.
const _reviewed = {
  '6fb60722-0bd9-5bc0-8ed6-0fb971ff7651', // Empolamento de solo.
  '8ea37d07-cf01-5c8c-b922-0162e1040054', // Calibragem de semeadoras.
  '0b51fd88-61e3-52b0-92b8-fdfd1cf70c33', // Interpretação de teste de hipótese.
  '113e27a1-5b2e-57a8-9cf1-a334f1d7ae9a', // Equação de NIOSH.
  '5d2e4c11-392d-55ef-8dbe-d0e7631b6f56', // Dosagem odontológica.
  'd86d584e-6b72-5e85-bf0a-2a8e23bf3165', // Norma de enfermagem.
};

void main() {
  final bank = jsonDecode(
    File('assets/catalogo/piloto.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final questions = (bank['questoes'] as List).cast<Map<String, dynamic>>();

  test('catálogo piloto lista questões de matemática fora da disciplina', () {
    final suspects = <String>[];
    for (final question in questions) {
      if (_reviewed.contains(question['id'])) continue;
      if (_mathSubjects.contains(question['materia']) &&
          _mathDiscipline.hasMatch(question['disciplina'] as String)) {
        continue;
      }
      final prompt = (question['enunciado'] as String)
          .replaceAll(RegExp(r'\s+'), ' ')
          .toLowerCase();
      if (_algebra.hasMatch(prompt) ||
          _percent.hasMatch(prompt) && _calculation.hasMatch(prompt)) {
        suspects.add('${question['id']} · ${question['disciplina']} · $prompt');
      }
    }
    expect(suspects, isEmpty, reason: suspects.join('\n'));
  });

  test('fatoração e porcentagem aparecem no treino de Matemática', () {
    for (final prefix in ['d25b1951', 'ffd952cc']) {
      final question = questions.singleWhere(
        (row) => (row['id'] as String).startsWith(prefix),
      );
      expect(question['tag'], containsPair('materia', 'mtm'));
    }
  });
}
