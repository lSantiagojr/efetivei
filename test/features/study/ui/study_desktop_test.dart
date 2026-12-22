import 'dart:math';

import 'package:efetivei/app/layout/breakpoints.dart';
import 'package:efetivei/app/widgets/app_panel.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/planner/data/plan_store.dart';
import 'package:efetivei/features/planner/domain/plan_controller.dart';
import 'package:efetivei/features/planner/domain/plan_edits.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Goals implements GoalSource {
  _Goals(this.goal);
  final Goal? goal;
  @override
  Future<Goal?> activeGoal() async => goal;
  @override
  Future<List<SubjectOption>> subjects() async => const [
    SubjectOption('pt', 'Português'),
  ];
  @override
  Future<bool> onboardingSeen() async => true;
}

void main() {
  for (final size in [
    const Size(400, 900),
    for (final width in [1024.0, 1366.0, 1920.0])
      for (final height in [768.0, 900.0, 1080.0]) Size(width, height),
  ]) {
    final width = size.width;
    for (final scenario in [
      'new',
      'populated',
      if (width == 1366 && size.height == 768) ...[
        'goalOnly',
        'oldPlan',
        'cardsOnly',
        'recentActivity',
      ],
    ]) {
      final populated = scenario == 'populated';
      final hasGoal =
          populated || scenario == 'goalOnly' || scenario == 'oldPlan';
      final hasPlan = populated || scenario == 'oldPlan';
      final firstRound = scenario == 'new';
      testWidgets(
        'Hoje e Plano em ${size.width}x${size.height}, cenário: $scenario',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.reset);
          final now = DateTime(2026, 12, 21);
          final goal = hasGoal
              ? const Goal(
                  id: 'g',
                  exam: 'Concurso',
                  levels: {'pt': SubjectLevel.medium},
                )
              : null;
          final startDate = planDay(now)
              .subtract(Duration(days: scenario == 'oldPlan' ? 14 : 0));
          final plan = SavedPlan(
            goalId: 'g',
            startDate: startDate,
            routine: (
              profile: StudyProfile(dailyMinutes: List.filled(7, 60)),
              fixedWeekdays: const {},
              reviewOnly: false,
            ),
            blocks: [
              StudyCalendarBlock(
                date: startDate,
                startMinute: 0,
                minutes: 25,
                subjectKey: 'pt',
                activity: StudyActivity.questions,
                topic: 'Crase',
              ),
            ],
            nextCursor: 0,
          );
          final registry = ActionRegistry()
            ..register(
              AppAction<Goal, PlanHistory>(
                name: 'plan.read',
                validate: (_) => [],
                execute: (_) =>
                    ActionSuccess((windows: [if (hasPlan) plan], revision: 0)),
              ),
            )
            ..register(
              AppAction<bool, PracticeSnapshot>(
                name: 'practice.open',
                validate: (_) => [],
                execute: (_) => ActionSuccess(PracticeSnapshot([], [])),
              ),
            );
          final goals = GoalController(registry, _Goals(goal));
          await goals.load();
          final session = Session(registry, () => now, Random(1), () {});
          if (scenario == 'cardsOnly') {
            session.restore(null, '{"cards": 1}', null);
          }
          if (scenario == 'recentActivity') {
            session.restore(
              null,
              '{"activityV1":[{"id":"a","kind":"freeStudy","at":"2026-12-20T10:00:00","subject":"pt","seconds":1800}]}',
              null,
            );
          }
          await session.planner.load(goal);
          Future<void> open(StudyTab tab) async {
            await tester.pumpWidget(
              StudyScope(
                session: session,
                child: GoalScope(
                  goals: goals,
                  child: MaterialApp(
                    home: Scaffold(
                      body: Builder(
                        builder: (context) => Padding(
                          padding: EdgeInsets.only(
                            left: isDesktop(context)
                                ? desktopMenuWidth(context)
                                : 0,
                          ),
                          child: studyView(tab),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          }

          await open(StudyTab.hoje);
          expect(find.text('Hoje'), findsOneWidget);
          expect(
            find.text('Seu dia'),
            width >= 960 ? findsOneWidget : findsNothing,
          );
          expect(
            find.text('Tenho 10 minutos'),
            width >= 960 ? findsOneWidget : findsNothing,
          );
          expect(tester.takeException(), isNull);
          if (width >= 960) {
            expect(
              find.text('Vamos começar com cinco questões?'),
              firstRound ? findsOneWidget : findsNothing,
            );
            expect(
              find.text('Montar minha semana'),
              hasPlan ? findsNothing : findsOneWidget,
            );
            if (scenario == 'oldPlan') {
              expect(find.text('Planejar próxima semana'), findsOneWidget);
            }
            double bottom(String label) => tester
                .getBottomRight(
                  find
                      .ancestor(
                        of: find.text(label),
                        matching: find.byType(AppPanel),
                      )
                      .first,
                )
                .dy;
            expect(
              max(bottom('Quero me testar'), bottom('Estudar com a turma')),
              closeTo(
                bottom(hasGoal ? 'Concurso' : 'Definir meu objetivo'),
                16,
              ),
            );
            final shortcuts = [
              find.text('Tenho 10 minutos'),
              find.text('Quero escolher a matéria'),
            ];
            expect(
              tester.getTopLeft(shortcuts[0]).dy,
              closeTo(tester.getTopLeft(shortcuts[1]).dy, 20),
            );
          }
          await open(StudyTab.plano);
          expect(find.text('Plano'), findsOneWidget);
          expect(find.text('Mensal'), findsOneWidget);
          if (width >= 960 && !hasPlan) {
            expect(
              tester.getBottomLeft(find.text('Mensal')).dy,
              lessThan(
                tester.getTopLeft(find.text('Escolha seus dias de estudo')).dy,
              ),
            );
          }
          if (width >= 960 && scenario != 'oldPlan') {
            expect(
              tester
                  .getTopLeft(
                    find
                        .textContaining(populated ? 'Crase' : 'Sem cronograma')
                        .first,
                  )
                  .dx,
              greaterThan(tester.getTopLeft(find.text('Mensal')).dx),
            );
          }
          if (width >= 960) {
            final horizontal = tester
                .stateList<ScrollableState>(find.byType(Scrollable))
                .where(
                  (state) =>
                      state.axisDirection == AxisDirection.right &&
                      state.position.maxScrollExtent > 0,
                );
            expect(horizontal, isEmpty);
          }
          if (width >= 960 && !hasPlan) {
            final confirmation = find.widgetWithText(
              FilledButton,
              'Conferir cronograma',
            );
            expect(tester.widget<FilledButton>(confirmation).onPressed, isNull);
            await tester.tap(find.widgetWithText(FilterChip, 'Seg'));
            await tester.pumpAndSettle();
            expect(
              tester.widget<FilledButton>(confirmation).onPressed,
              hasGoal ? isNotNull : isNull,
            );
            expect(find.text('30 min · 1 dia de estudo'), findsOneWidget);
          }
          for (final mode in ['Mensal', 'Diário', 'Semanal']) {
            await tester.ensureVisible(find.text(mode));
            await tester.tap(find.text(mode));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}
