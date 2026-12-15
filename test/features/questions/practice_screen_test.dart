import 'dart:convert';
import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/questions/domain/practice_queue.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

void main() {
  test('revisão sem erro pendente abre o treino do mesmo assunto', () {
    PracticeQuestion question(String id, String topic) => PracticeQuestion(
      id: id,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      subjectKey: 'pt',
      subjectLabel: 'Português',
      topic: topic,
      bookmarked: false,
      payload: '{}',
    );
    final queue = PracticeQueue.topic(
      PracticeSnapshot([question('a', 'Crase'), question('b', 'Regência')], []),
      'errors',
      subject: 'pt',
      topic: 'Crase',
    );
    expect(queue.mode, 'practice');
    expect(queue.rows.single.id, 'a');
  });

  testWidgets('treino mostra o texto e só corrige após confirmar uma vez', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final registry = ActionRegistry();
    final session = Session(
      registry,
      DateTime.now,
      Random(1),
      () => fail('Falha ao salvar'),
    );
    final question = PracticeQuestion(
      id: const Uuid().v4(),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      subjectKey: 'pt',
      subjectLabel: 'Português',
      topic: 'Crase',
      bookmarked: false,
      payload: jsonEncode({
        'prompt': 'O uso está correto?',
        'passage': 'Voltamos à pé.',
        'source': 'Autoral',
        'options': {'C': 'Certo', 'E': 'Errado'},
        'answer': 'E',
        'profiles': {},
        'explanation': 'Escreve-se a pé.',
      }),
    );
    final submissions = <PracticeSubmission>[];
    registry.register(
      AppAction<bool, PracticeSnapshot>(
        name: 'practice.open',
        validate: (_) => const [],
        execute: (_) async => ActionSuccess(PracticeSnapshot([question], [])),
      ),
    );
    registry.register(
      AppAction<PracticeSubmission, bool>(
        name: 'practice.answer',
        validate: (_) => const [],
        execute: (input) async {
          submissions.add(input);
          return ActionSuccess(input.choice == 'E');
        },
      ),
    );
    registry.register(
      AppAction<String, String>(
        name: 'study.select',
        validate: (_) => const [],
        execute: (value) async => ActionSuccess(value),
      ),
    );
    await tester.pumpWidget(
      StudyScope(
        session: session,
        child: const MaterialApp(home: BankPracticeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Começar · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Voltamos à pé.'), findsOneWidget);
    await tester.tap(find.text('Errado'));
    await tester.pumpAndSettle();
    expect(find.text('Escreve-se a pé.'), findsNothing);
    await tester.tap(find.text('Confirmar resposta'));
    await tester.tap(find.text('Confirmar resposta'));
    await tester.pumpAndSettle();
    expect(submissions.single.questionId, question.id);
    expect(find.text('Resposta correta'), findsOneWidget);
    expect(find.text('Escreve-se a pé.'), findsOneWidget);
    expect(session.count('answers'), 1);
    await tester.tap(find.text('Ver resultado'));
    await tester.pumpAndSettle();
    expect(find.text('1 de 1 acertos'), findsOneWidget);
  });
}
