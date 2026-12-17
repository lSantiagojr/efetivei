import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/mock/ui/mock_services.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/mock/ui/mock_hub_screen.dart';
import 'package:efetivei/features/planner/data/plan_store.dart';
import 'package:efetivei/features/planner/domain/plan_controller.dart';
import 'package:efetivei/features/planner/domain/plan_edits.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/questions/domain/practice_queue.dart';
import 'package:efetivei/features/questions/ui/content_picker.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class _Goals implements GoalSource {
  const _Goals([this.goal]);
  final Goal? goal;
  @override
  Future<Goal?> activeGoal() async => goal;
  @override
  Future<List<SubjectOption>> subjects() async => [];
  @override
  Future<bool> onboardingSeen() async => true;
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Trilha de 315 min preserva o bloco em $brightness', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 740);
      addTearDown(t.view.reset);
      final now = DateTime(2026, 12, 17, 9);
      const goal = Goal(
        id: 'g',
        exam: 'Concurso',
        levels: {'pt': SubjectLevel.medium},
      );
      final plan = SavedPlan(
        goalId: 'g',
        routine: (
          profile: StudyProfile(dailyMinutes: List.filled(7, 315)),
          fixedWeekdays: const {},
          reviewOnly: false,
        ),
        startDate: planDay(now),
        blocks: [
          StudyCalendarBlock(
            date: planDay(now),
            startMinute: 0,
            minutes: 315,
            subjectKey: 'pt',
            activity: StudyActivity.questions,
          ),
        ],
        nextCursor: 0,
      );
      final registry = ActionRegistry()
        ..register(
          AppAction<Goal, PlanHistory>(
            name: 'plan.read',
            validate: (_) => [],
            execute: (_) => ActionSuccess((windows: [plan], revision: 0)),
          ),
        );
      final session = Session(
        registry,
        () => now,
        Random(1),
        () => fail('Gravação inesperada'),
      );
      final goals = GoalController(registry, const _Goals(goal));
      await goals.load();
      await session.planner.load(goal);
      await t.pumpWidget(
        StudyScope(
          session: session,
          child: GoalScope(
            goals: goals,
            child: MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                  textScaler: const TextScaler.linear(2),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: Scaffold(body: studyView(StudyTab.hoje)),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final start = find.text('Concluir sessão 1 · 50 min');
      await t.scrollUntilVisible(start, 210);
      await t.pumpAndSettle();
      await t.tap(start);
      await t.pumpAndSettle();
      expect(find.text('1 de 7 sessões'), findsOneWidget);
      final undo = find.text('Desfazer última sessão');
      await t.ensureVisible(undo);
      await t.pumpAndSettle();
      await t.tap(undo);
      await t.pumpAndSettle();
      expect(find.text('0 de 7 sessões'), findsOneWidget);
      expect(session.planner.onDay(planDay(now)).single.minutes, 315);
      expect(session.planner.revision, 0);
      expect(t.takeException(), isNull);
    });
    for (final choice in [
      'Tenho 10 minutos',
      'Quero escolher a matéria',
      'Quero me testar',
      'Estudar com a turma',
    ]) {
      testWidgets('Hoje · $choice · 320 dp, 200%, $brightness', (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 740);
        addTearDown(t.view.reset);
        final date = DateTime(2026, 12, 17, 9);
        final registry = ActionRegistry()
          ..register(
            AppAction<bool, PracticeSnapshot>(
              name: 'practice.open',
              validate: (_) => [],
              execute: (_) => ActionSuccess(
                PracticeSnapshot([
                  for (var i = 0; i < 8; i++)
                    PracticeQuestion(
                      id: 'q$i',
                      createdAt: date,
                      updatedAt: date,
                      subjectKey: 'pt',
                      subjectLabel: 'Português',
                      topic: 'Crase',
                      bookmarked: false,
                      payload: '{}',
                    ),
                ], []),
              ),
            ),
          )
          ..register(
            AppAction<bool, List<MockSession>>(
              name: 'mock.list',
              validate: (_) => [],
              execute: (_) => const ActionSuccess(<MockSession>[]),
            ),
          );
        final session = Session(registry, () => date, Random(1), () {})
          ..restore(null, '{"name":"Ana Luz"}', null);
        final goals = GoalController(registry, const _Goals());
        await goals.load();
        if (choice == 'Quero me testar') {
          await t.runAsync(loadExamCatalog);
          await t.runAsync(const MockServices().loadPapers);
        }
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(body: studyView(StudyTab.hoje)),
            ),
            GoRoute(
              path: '/salas',
              builder: (_, _) => const Scaffold(body: Text('Destino Salas')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await t.pumpWidget(
          StudyScope(
            session: session,
            child: GoalScope(
              goals: goals,
              child: MaterialApp.router(
                routerConfig: router,
                theme: ThemeData(brightness: brightness),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2),
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Bom dia, Ana'), findsOneWidget);
        Future<void> tap(String label) async {
          final target = find.text(label);
          await t.scrollUntilVisible(
            target,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          await t.tap(target);
          if (label == 'Quero me testar') {
            for (
              var i = 0;
              i < 60 && find.text('Escolha o caminho').evaluate().isEmpty;
              i++
            ) {
              await t.pump(const Duration(milliseconds: 50));
              await t.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 30)),
              );
            }
          }
          await t.pumpAndSettle();
        }

        await tap('Hoje quero outra coisa');
        await tap(choice);
        switch (choice) {
          case 'Tenho 10 minutos':
            expect(find.text('Começar · 5'), findsOneWidget);
            await t.scrollUntilVisible(
              find.byType(TextFormField),
              160,
              scrollable: find.byType(Scrollable).first,
            );
            expect(
              t.widget<TextFormField>(find.byType(TextFormField)).initialValue,
              '10',
            );
            expect(
              t
                  .widget<ChoiceChip>(
                    find.widgetWithText(ChoiceChip, 'Corrigir no final'),
                  )
                  .selected,
              isTrue,
            );
          case 'Quero escolher a matéria':
            expect(find.byType(ContentPicker), findsOneWidget);
            expect(
              t
                  .widget<ContentPicker>(find.byType(ContentPicker))
                  .selection
                  .subjects,
              isEmpty,
            );
          case 'Quero me testar':
            expect(find.byType(MockHubScreen), findsOneWidget);
            expect(find.text('Escolha o caminho'), findsOneWidget);
          case 'Estudar com a turma':
            expect(find.text('Destino Salas'), findsOneWidget);
        }
        expect(t.takeException(), isNull);
      });
    }
  }
}
