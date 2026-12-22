import 'dart:math';

import 'package:efetivei/app/widgets/option_tile.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/stats/ui/stats_screen.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Source implements GoalSource {
  _Source(this.withGoal);
  final bool withGoal;
  @override
  Future<Goal?> activeGoal() async => withGoal
      ? const Goal(
          exam: 'Concurso para analista da administração pública',
          levels: {'catalog:pt': SubjectLevel.medium},
        )
      : null;
  @override
  Future<List<SubjectOption>> subjects() async => const [
    SubjectOption('catalog:pt', 'Português e interpretação de textos'),
  ];
  @override
  Future<bool> onboardingSeen() async => true;
}

Future<void> showStats(
  WidgetTester tester, {
  required int count,
  required Brightness brightness,
  required double scale,
  bool withGoal = true,
}) async {
  // Lido antes da tela: o asset grande não termina no relógio falso.
  await tester.runAsync(loadExamCatalog);
  final date = DateTime(2026, 12, 15);
  final registry = ActionRegistry();
  final goals = GoalController(registry, _Source(withGoal));
  await goals.load();
  final session = Session(
    registry,
    () => date,
    Random(1),
    () => fail('Gravação inesperada'),
  );
  final snapshot = PracticeSnapshot(
    [
      PracticeQuestion(
        id: 'q',
        createdAt: date,
        updatedAt: date,
        subjectKey: 'pt',
        subjectLabel: 'Português',
        topic: 'Crase',
        bookmarked: false,
        payload: '{}',
      ),
    ],
    [
      for (var i = 0; i < count; i++)
        PracticeAttempt(
          id: 'a$i',
          createdAt: date,
          updatedAt: date,
          questionId: 'q',
          selected: 'A',
          expected: 'A',
          mode: 'sala',
          guessed: i == 0,
          answeredMillis: date.millisecondsSinceEpoch,
        ),
    ],
  );
  registry.register(
    AppAction<bool, PracticeSnapshot>(
      name: 'practice.open',
      validate: (_) => const [],
      execute: (_) async => ActionSuccess(snapshot),
    ),
  );
  await tester.pumpWidget(
    StudyScope(
      session: session,
      child: GoalScope(
        goals: goals,
        child: MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: const StatsScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('320 dp a 200% com rolagem e chutes em $brightness', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.reset);
      await showStats(tester, count: 10, brightness: brightness, scale: 2);
      expect(find.textContaining('Vale revisar'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Chutes: 1 · Certos: 1'), 160);
      expect(find.text('Chutes: 1 · Certos: 1'), findsOneWidget);
      await tester.scrollUntilVisible(find.byType(OptionTile), 180);
      expect(
        tester.getSize(find.byType(OptionTile)).height,
        greaterThanOrEqualTo(48),
      );
      await tester.scrollUntilVisible(
        find.text('Tempo médio por resposta'),
        180,
      );
      expect(find.text('Sala'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('amostra pequena sem percentual e treino da matéria', (
    tester,
  ) async {
    await showStats(tester, count: 9, brightness: Brightness.light, scale: 1);
    await tester.scrollUntilVisible(find.textContaining('Ainda é cedo'), 120);
    expect(find.textContaining('%'), findsNothing);
    final tile = find.byType(OptionTile);
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<BankPracticeScreen>(find.byType(BankPracticeScreen))
          .initialSubject,
      'pt',
    );
  });
  testWidgets('histórico vazio oferece o primeiro treino', (tester) async {
    await showStats(tester, count: 0, brightness: Brightness.dark, scale: 1);
    expect(find.textContaining('Responda no treino'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Primeiro treino'), 120);
    expect(find.text('Primeiro treino'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });
}
