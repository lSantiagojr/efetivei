import 'dart:math';

import 'package:efetivei/app/layout/breakpoints.dart';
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
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    for (final populated in [false, true]) {
      testWidgets('Hoje e Plano em $width, com cronograma: $populated', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.reset);
        final now = DateTime(2026, 12, 21);
        final goal = populated
            ? const Goal(
                id: 'g',
                exam: 'Concurso',
                levels: {'pt': SubjectLevel.medium},
              )
            : null;
        final plan = SavedPlan(
          goalId: 'g',
          startDate: planDay(now),
          routine: (
            profile: StudyProfile(dailyMinutes: List.filled(7, 60)),
            fixedWeekdays: const {},
            reviewOnly: false,
          ),
          blocks: [
            StudyCalendarBlock(
              date: planDay(now),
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
              execute: (_) => ActionSuccess((windows: [plan], revision: 0)),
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
        await open(StudyTab.plano);
        expect(find.text('Plano'), findsOneWidget);
        expect(find.text('Mensal'), findsOneWidget);
        if (width >= 960) {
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
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.right,
            ),
            findsNothing,
          );
        }
        for (final mode in ['Mensal', 'Diário', 'Semanal']) {
          await tester.tap(find.text(mode));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
