import 'dart:convert';
import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/questions/domain/practice_queue.dart';
import 'package:efetivei/features/questions/ui/question_player.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

void main() {
  testWidgets('mais questões mantém cinco por rodada e prioriza inéditas', (
    tester,
  ) async {
    final registry = ActionRegistry();
    final now = DateTime(2026);
    final session = Session(registry, () => now, Random(1), () {});
    addTearDown(session.dispose);
    registry.register(
      AppAction<bool, PracticeSnapshot>(
        name: 'practice.open',
        validate: (_) => const [],
        execute: (_) => ActionSuccess(
          PracticeSnapshot([
            for (var i = 0; i < 8; i++)
              PracticeQuestion(
                id: '$i',
                createdAt: now,
                updatedAt: now,
                subjectKey: 'pt',
                subjectLabel: 'Português',
                topic: 'Crase',
                bookmarked: false,
                payload: jsonEncode({
                  'prompt': 'Questão $i',
                  'source': 'Autoral',
                  'options': {'C': 'Certo', 'E': 'Errado'},
                  'answer': 'E',
                }),
              ),
          ], []),
        ),
      ),
    );
    await tester.pumpWidget(
      StudyScope(
        session: session,
        child: const MaterialApp(home: BankPracticeScreen(quick: true)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Começar · 5'));
    await tester.pumpAndSettle();
    final player = find.byType(QuestionPlayerScreen);
    List<String> ids() => tester
        .widget<QuestionPlayerScreen>(player)
        .round
        .entries
        .map((entry) => entry.question.id)
        .toList();
    final first = ids();
    expect(first, hasLength(5));
    Navigator.of(tester.element(player)).pop(RoundNext.more);
    await tester.pumpAndSettle();
    final second = ids();
    expect(second, hasLength(5));
    expect(second.take(3).every((id) => !first.contains(id)), isTrue);
    expect(second.skip(3).every(first.contains), isTrue);
  });

  for (final goal in [false, true]) {
    testWidgets('treino aplica seleção inicial conforme objetivo: $goal', (
      tester,
    ) async {
      final registry = ActionRegistry();
      final now = DateTime.utc(2026);
      final session = Session(registry, () => now, Random(1), () {});
      addTearDown(session.dispose);
      registry.register(
        AppAction<bool, PracticeSnapshot>(
          name: 'practice.open',
          validate: (_) => const [],
          execute: (_) => ActionSuccess(
            PracticeSnapshot([
              for (final id in ['pt', 'mat'])
                PracticeQuestion(
                  id: id,
                  createdAt: now,
                  updatedAt: now,
                  subjectKey: id,
                  subjectLabel: id == 'pt' ? 'Português' : 'Matemática',
                  topic: id == 'pt' ? 'Crase' : 'Frações',
                  bookmarked: false,
                  payload: '{}',
                ),
            ], []),
          ),
        ),
      );
      await tester.pumpWidget(
        StudyScope(
          session: session,
          child: MaterialApp(
            home: BankPracticeScreen(
              subjects: goal ? const ['catalog:pt'] : const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(goal ? 'Começar · 1' : 'Começar · 2'), findsOneWidget);
      expect(
        find.text(goal ? '1 matéria selecionada' : '2 matérias selecionadas'),
        findsOneWidget,
      );
      if (goal) {
        await tester.tap(find.text('Escolher matérias e assuntos'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tudo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Usar seleção'));
        await tester.pumpAndSettle();
        expect(find.text('Começar · 2'), findsOneWidget);
      }
    });
  }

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

  for (final brightness in Brightness.values) {
    testWidgets(
      'assunto estrito vazio a 320 dp e texto 2x em ${brightness.name}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 650);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final registry = ActionRegistry();
        final now = DateTime.utc(2026);
        final session = Session(registry, () => now, Random(1), () {});
        registry.register(
          AppAction<bool, PracticeSnapshot>(
            name: 'practice.open',
            validate: (_) => const [],
            execute: (_) => ActionSuccess(
              PracticeSnapshot([
                PracticeQuestion(
                  id: 'outra',
                  createdAt: now,
                  updatedAt: now,
                  subjectKey: 'pt',
                  subjectLabel: 'Português',
                  topic: 'Regência',
                  bookmarked: false,
                  payload: '{}',
                ),
              ], []),
            ),
          ),
        );
        await tester.pumpWidget(
          StudyScope(
            session: session,
            child: MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: const BankPracticeScreen(
                strictTopic: true,
                initialSubject: 'pt',
                initialTopic: 'Crase',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final start = find.widgetWithText(FilledButton, 'Começar');
        expect(tester.widget<FilledButton>(start).onPressed, isNull);
        expect(tester.getSize(start).height, greaterThanOrEqualTo(48));
        expect(
          find.textContaining('Ainda não há questões deste assunto'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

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
    final deliveries = <List<PracticeSubmission>>[];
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
      AppAction<List<PracticeSubmission>, List<bool>>(
        name: 'practice.submit_round',
        validate: (_) => const [],
        execute: (answers) async {
          deliveries.add(answers);
          return ActionSuccess([
            for (final answer in answers) answer.choice == 'E',
          ]);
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
    await tester.tap(find.text('Próxima'));
    await tester.pumpAndSettle();
    expect(find.text('1 de 1 acertos'), findsOneWidget);
    await tester.tap(find.text('Mais questões destas'));
    await tester.pumpAndSettle();
    expect(submissions, hasLength(1));
    await tester.tap(find.text('Errado'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar resposta'));
    await tester.pumpAndSettle();
    expect(submissions, hasLength(2));
    expect(submissions.map((attempt) => attempt.id).toSet(), hasLength(2));
    await tester.tap(find.text('Próxima'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trocar conteúdo'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Corrigir no final'), 120);
    await tester.tap(find.text('Corrigir no final'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Começar · 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Errado'));
    await tester.pumpAndSettle();
    expect(find.text('Escreve-se a pé.'), findsNothing);
    expect(deliveries, isEmpty);
    await tester.tap(find.text('Próxima'));
    await tester.pumpAndSettle();
    expect(submissions, hasLength(2));
    expect(deliveries.single.single.choice, 'E');
    expect(find.text('1 de 1 acertos'), findsOneWidget);
  });
}
