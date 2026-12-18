import 'dart:math';

import 'package:drift/native.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/mock/data/mock_store.dart';
import 'package:efetivei/features/planner/data/plan_store.dart';
import 'package:efetivei/features/planner/domain/plan_controller.dart';
import 'package:efetivei/features/planner/domain/plan_edits.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Goals implements GoalSource {
  @override
  Future<Goal?> activeGoal() async => const Goal(
    id: 'g',
    exam: 'Prefeitura de Boa Viagem',
    catalogExamId: 'prefeitura-boa-viagem-psicopedagogo',
    levels: {'pt': SubjectLevel.medium, 'mtm': SubjectLevel.medium},
  );
  @override
  Future<List<SubjectOption>> subjects() async => const [
    SubjectOption('pt', 'Português'),
    SubjectOption('mtm', 'Matemática'),
  ];
  @override
  Future<bool> onboardingSeen() async => true;
}

void main() {
  testWidgets('simulado do cronograma conclui o bloco e oferece o ajuste', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 1600);
    addTearDown(t.view.reset);
    final now = DateTime(2026, 12, 15, 9);
    final db = AppDatabase(NativeDatabase.memory());
    final registry = ActionRegistry();
    PracticeStore(db, () => now).register(registry);
    MockStore(db, () => now).register(registry);
    final goals = GoalController(registry, _Goals());
    final s = Session(registry, () => now, Random(0), () => fail('erro'));
    var plan = SavedPlan(
      goalId: 'g',
      routine: (
        profile: StudyProfile(dailyMinutes: List.filled(7, 60)),
        fixedWeekdays: const {},
        reviewOnly: false,
      ),
      startDate: planDay(now),
      blocks: [
        StudyCalendarBlock(
          date: planDay(now),
          startMinute: 0,
          minutes: 30,
          subjectKey: wholeExamKey,
          activity: StudyActivity.mockExam,
          topic: miniMockTopic,
        ),
      ],
      nextCursor: 0,
    );
    var writes = 0;
    registry.register(
      AppAction<Goal, PlanHistory>(
        name: 'plan.read',
        validate: (_) => const [],
        execute: (_) async =>
            ActionSuccess((windows: [plan], revision: writes)),
      ),
    );
    registry.register(
      AppAction<PlanSave, PlanHistory>(
        name: 'plan.save',
        validate: (_) => const [],
        execute: (request) async {
          plan = request.plan;
          return ActionSuccess((windows: [plan], revision: ++writes));
        },
      ),
    );
    // Banco e assets usam E/S real: alterna entre ela e os quadros.
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await t.runAsync(() async {
      await goals.load();
      await registry.run('practice.open', true);
      await s.planner.load(goals.goal);
    });
    await t.pumpWidget(
      StudyScope(
        session: s,
        child: GoalScope(
          goals: goals,
          child: MaterialApp(home: Scaffold(body: studyView(StudyTab.hoje))),
        ),
      ),
    );
    await settle();
    Future<void> tap(String name) async {
      await t.ensureVisible(find.text(name).first);
      await t.pump();
      await t.tap(find.text(name).first);
      await settle();
    }

    await t.scrollUntilVisible(find.text('Iniciar atividade'), 180);
    await tap('Iniciar atividade');
    await tap('Começar');
    expect(find.textContaining('Questão 1 de'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Finalizar prova'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tap('Finalizar prova');
    await tap('Finalizar');
    expect(plan.blocks.single.state, CalendarBlockState.completed);
    expect(writes, 1);

    await t.pageBack();
    await settle();
    await t.pageBack();
    await settle();
    expect(find.text('Ajustar os próximos dias?'), findsOneWidget);
    await tap('Agora não');
    expect(writes, 1);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    expect(t.takeException(), isNull);
  });
}
