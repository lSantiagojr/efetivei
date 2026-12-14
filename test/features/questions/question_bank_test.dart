import 'dart:convert';
import 'dart:io';

import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/data/catalog_seed.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/questions/data/question_asset.dart';
import 'package:efetivei/features/questions/domain/question_bank.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExamCatalog catalog;
  late QuestionBank bank;
  setUpAll(() async {
    catalog = await loadExamCatalog();
    bank = await loadAuthoredQuestions(catalog);
  });
  test('lê o lote autoral real com apoio, comentários e tags', () {
    expect(bank.questions, hasLength(210));
    expect(
      bank.questions.where((q) => q.format == QuestionFormat.trueFalse),
      hasLength(72),
    );
    expect(bank.questions.where((q) => q.options.length == 5), hasLength(138));
    expect(
      bank.questions.every(
        (q) =>
            q.source == 'Autoral' &&
            q.style != null &&
            q.tag.topic != null &&
            q.explanation!.isNotEmpty,
      ),
      isTrue,
    );
    expect(bank.questions.any((q) => q.passage != null), isTrue);
    expect(bank.select('dc', topic: 'Organização do Estado'), hasLength(4));
    expect(bank.select('dppe', topic: 'Juiz das garantias'), hasLength(1));
  });
  test('não confunde matemática, lógica, financeira nem estilo e origem', () {
    expect(bank.select('mat'), hasLength(20));
    expect(bank.select('mtm'), hasLength(11));
    expect(bank.select('mfin', topic: 'Juros simples'), hasLength(4));
    expect(bank.select('esp'), isEmpty);
    expect(
      bank.select('pt', format: QuestionFormat.trueFalse, optionCount: 5),
      isEmpty,
    );
    expect(bank.select('catalog:da').length, bank.select('da').length);
  });
  test('confere siglas da semente contra o fluxo de objetivos', () {
    final existing = [
      for (final row in catalogSeed) SubjectOption(row.$1, row.$2),
    ];
    for (final id in ['dc', 'da', 'dpe', 'dppe', 'dci', 'dpci', 'leg']) {
      final s = catalog.subject(id)!;
      final option = SubjectDraft(
        s.name,
        s.topics,
        catalogId: id,
      ).option(existing);
      expect(option.id, id == 'leg' ? 'catalog:leg' : id);
    }
  });
  test(
    'rejeita gabarito ausente, id duplicado, colisão de esp e versão errada',
    () {
      final data = jsonDecode(File(authoredAsset).readAsStringSync()) as Map;
      final row = (data['questoes'] as List).first as Map;
      QuestionBank decode(List rows) =>
          QuestionBank.decode(jsonEncode({...data, 'questoes': rows}), catalog);
      expect(() => decode([row, row]), throwsFormatException);
      expect(
        () => decode([
          {...row, 'gabarito': 'Z'},
        ]),
        throwsFormatException,
      );
      expect(
        () => decode([
          {
            ...row,
            'materia': 'esp',
            'tag': {'materia': 'esp', 'topico': null},
          },
        ]),
        throwsFormatException,
      );
      expect(
        () => decode([
          {
            ...row,
            'tag': {'materia': 'pt', 'topico': 'Juros simples'},
          },
        ]),
        throwsFormatException,
      );
      expect(
        decode([
          {...row, 'status': 'pendente'},
        ]).questions,
        isEmpty,
      );
      data['catalogo'] = -1;
      expect(() => decode([]), throwsFormatException);
    },
  );
  final full = Platform.environment['EFETIVEI_BANCO_TESTE'];
  if (full != null) {
    test('importa o piloto completo sem confundir específicas e espanhol', () {
      final all = QuestionBank.decode(File(full).readAsStringSync(), catalog);
      expect(all.questions, hasLength(3174));
      expect(all.select('ped').length, greaterThanOrEqualTo(329));
      expect(all.select('esp'), isEmpty);
      const profile = 'boa-viagem-2026/79';
      expect(all.select('ped', profile: profile, block: 'P1'), hasLength(76));
      expect(all.select('ped', profile: profile, block: 'P2'), hasLength(83));
      expect(
        all.select('ped', profile: profile, block: 'P2', optionCount: 5),
        hasLength(68),
      );
      expect(() => all.select('ped', block: 'P2'), throwsArgumentError);

      expect(all.questions.where((q) => q.options.length == 4), hasLength(42));
    });
  }
}
