import 'package:efetivei/features/questions/domain/question_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('agrupa nomes por caixa e espaço mantendo os IDs originais', () {
    const labels = {
      'a': 'Administração Estratégica',
      'b': ' Administração  estratégica ',
      'c': 'Administração Pública',
    };
    expect(groupSubjects(labels), {
      'administração estratégica': ['a', 'b'],
      'administração pública': ['c'],
    });
    expect(labels['b'], ' Administração  estratégica ');
    expect(subjectDisplayLabel([labels['b']!, labels['a']!]), labels['a']);
  });

  test('normaliza quebra simples e mantém parágrafos, listas e marcação', () {
    expect(
      displayQuestionPrompt(
        'Uma de <u>30\r\nmil</u>.\r\n\r\nLeia:\r\nI - A\r\nII - B\r\n'
        '1. C\r\n2) D\r\n• E\r\n- F',
      ),
      'Uma de <u>30 mil</u>.\n\nLeia:\nI - A\nII - B\n1. C\n2) D\n• E\n- F',
    );
    expect(displayQuestionPrompt(''), '');
    expect(displayQuestionPrompt('30  \n  mil\n'), '30 mil\n');
  });
}
