import 'package:efetivei/features/goal/domain/text_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? exam(String v) => nameProblem(v, what: 'o concurso', min: 3);

  test('aceita nomes reais de concurso', () {
    for (final ok in [
      'INSS',
      'TRT 2ª Região',
      'Polícia Civil - SP (2026)',
      'Câmara de São José, nível médio',
    ]) {
      expect(exam(ok), isNull, reason: ok);
    }
  });

  test('recusa respostas vazias, sem letras ou de outra pergunta', () {
    for (final bad in ['', '   ', 'sim', 'Não', 'ok', '12345', 'aaaaaa', 'x']) {
      expect(exam(bad), isNotNull, reason: bad);
    }
  });

  test('recusa marcação e script', () {
    for (final bad in [
      '<script>alert(1)</script>',
      '{{7*7}}',
      r'${evil}',
      'a` rm -rf',
    ]) {
      expect(exam(bad), isNotNull, reason: bad);
    }
  });

  test('limpa caracteres de controle e espaços', () {
    expect(cleanText('  TRT\u0000  2ª\n\tRegião​ '), 'TRT 2ª Região');
    expect(exam('a' * 121), isNotNull);
  });
}
