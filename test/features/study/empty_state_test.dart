import 'dart:convert';
import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _NoGoal implements GoalSource {
  @override
  Future<Goal?> activeGoal() async => null;
  @override
  Future<List<SubjectOption>> subjects() async => const [];
  @override
  Future<bool> onboardingSeen() async => true;
}

void main() {
  final t = DateTime(2026, 12, 15, 9);
  late ActionRegistry registry;
  late Session session;

  setUp(() {
    registry = ActionRegistry();
    registry.register(
      AppAction<String, String>(
        name: 'study.select',
        validate: (_) => const [],
        execute: (value) async => ActionSuccess(value),
      ),
    );
    registry.register(
      AppAction<bool, PracticeSnapshot>(
        name: 'practice.open',
        validate: (_) => const [],
        execute: (_) async => ActionSuccess(
          PracticeSnapshot([
            for (var i = 0; i < 8; i++)
              PracticeQuestion(
                id: 'q$i',
                createdAt: t,
                updatedAt: t,
                subjectKey: 'pt',
                subjectLabel: 'Português',
                topic: 'Crase',
                bookmarked: false,
                payload: jsonEncode({
                  'source': 'Autoral',
                  'prompt': 'Enunciado',
                  'options': {'A': 'Certa', 'B': 'Outra'},
                  'answer': 'A',
                }),
              ),
          ], const []),
        ),
      ),
    );
    session = Session(registry, () => t, Random(1), () {});
  });

  Future<void> open(WidgetTester tester, bool dark) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GoalScope(
        goals: GoalController(registry, _NoGoal()),
        child: StudyScope(
          session: session,
          child: MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 680),
                textScaler: TextScaler.linear(2),
              ),
              child: Scaffold(body: studyView(StudyTab.salas)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final dark in [true, false]) {
    testWidgets(
      'Salas sem login oferece Google e não cria sala local · $dark',
      (tester) async {
        await open(tester, dark);
        expect(find.textContaining('até 9 pessoas'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Entrar com Google'), 180);
        expect(tester.takeException(), isNull);
        expect(find.text('Entrar com Google'), findsOneWidget);
        expect(find.text('Criar sala'), findsNothing);
        expect(find.text('Inserir código'), findsNothing);
      },
    );
  }
}
