import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/planner/data/plan_store.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Goals implements GoalSource {
  @override
  Future<Goal?> activeGoal() async =>
      const Goal(id: 'g', exam: 'Piloto', levels: {'pt': SubjectLevel.medium});
  @override
  Future<List<SubjectOption>> subjects() async => [
    const SubjectOption('pt', 'Português'),
  ];
  @override
  Future<bool> onboardingSeen() async => true;
}

void main() {
  testWidgets(
    'em 320dp configura, volta da prévia, aplica e conclui no calendário',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 800);
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final registry = ActionRegistry();
      final goals = GoalController(registry, _Goals());
      await goals.load();
      final s = Session(
        registry,
        () => DateTime(2026, 12, 14, 9),
        Random(0),
        () => fail('erro'),
      );
      var writes = 0;
      registry.register(
        AppAction<Goal, PlanHistory>(
          name: 'plan.read',
          validate: (_) => const [],
          execute: (_) async => ActionSuccess((windows: const [], revision: 0)),
        ),
      );
      registry.register(
        AppAction<bool, PracticeSnapshot>(
          name: 'practice.open',
          validate: (_) => const [],
          execute: (_) async => ActionSuccess(PracticeSnapshot([], [])),
        ),
      );
      registry.register(
        AppAction<PlanInputs, Map<String, StudyInventory>>(
          name: 'plan.inventory',
          validate: (_) => const [],
          execute: (_) async => ActionSuccess({
            'pt': StudyInventory(
              topics: {
                StudyActivity.theory: ['Crase'],
              },
            ),
          }),
        ),
      );
      registry.register(
        AppAction<PlanSave, PlanHistory>(
          name: 'plan.save',
          validate: (_) => const [],
          execute: (request) async =>
              ActionSuccess((windows: [request.plan], revision: ++writes)),
        ),
      );
      await s.planner.load(goals.goal);
      await t.pumpWidget(
        StudyScope(
          session: s,
          child: GoalScope(
            goals: goals,
            child: MaterialApp(home: Scaffold(body: studyView(StudyTab.plano))),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String name) async {
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        final finder = find.text(name).first;
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await tap('Criar cronograma');
      await tap('Mais detalhes: ajustar dia a dia');
      await t.enterText(find.byType(TextField).first, '37');
      await tap('Ver prévia');
      expect(writes, 0);
      expect(find.text('Prévia da semana'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField).first).controller!.text,
        '37',
      );
      await tap('Ver prévia');
      await tap('Aplicar cronograma');
      expect(writes, 1);
      // 37 min informados: a folga deixa um bloco de 35.
      expect(s.planner.onDay(s.now()).single.minutes, 35);
      await tap('Leitura · Português');
      await tap('Marcar como concluído');
      expect(writes, 2);
      expect(
        s.planner.onDay(s.now()).single.state,
        CalendarBlockState.completed,
      );
      expect(t.takeException(), isNull);
    },
  );
}
