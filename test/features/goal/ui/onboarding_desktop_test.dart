import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/account/ui/account_screen.dart';
import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/goal/ui/onboarding_screen.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/study_scope.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Source implements GoalSource {
  @override
  Future<Goal?> activeGoal() async => null;
  @override
  Future<List<SubjectOption>> subjects() async => [];
  @override
  Future<bool> onboardingSeen() async => false;
}

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    for (final editing in [false, true]) {
      testWidgets('Objetivo em $width dp (editing: $editing)', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        addTearDown(tester.view.reset);
        final registry = ActionRegistry();
        final goals = GoalController(registry, _Source());
        await goals.load();
        final session = Session(
          registry,
          () => DateTime(2026, 12, 21),
          Random(1),
          () {},
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              examCatalogProvider.overrideWith((_) async => ExamCatalog.empty),
            ],
            child: StudyScope(
              session: session,
              child: GoalScope(
                goals: goals,
                child: MaterialApp(
                  home: OnboardingScreen(editing: editing, onDone: () {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            editing ? 'O que você vai estudar?' : 'Como podemos te chamar?',
          ),
          findsOneWidget,
        );
        expect(
          find.text(editing ? 'Meu objetivo' : 'Primeiro acesso'),
          width >= 960 ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
        if (editing && width >= 960) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            ProviderScope(
              child: StudyScope(
                session: session,
                child: GoalScope(
                  goals: goals,
                  child: const MaterialApp(home: AccountScreen()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Nome e foto'), findsOneWidget);
          expect(find.text('Meu edital'), findsOneWidget);
          expect(find.text('Salvar perfil'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
