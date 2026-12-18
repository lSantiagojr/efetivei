import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart' show PracticeAttempt;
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
import 'package:efetivei/features/questions/ui/question_player.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/domain/trail_sessions.dart';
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
  Future<List<SubjectOption>> subjects() async => [
    const SubjectOption('pt', 'Português'),
  ];
  @override
  Future<bool> onboardingSeen() async => true;
}

void main() {
  for (final (brightness, availabilityOnly, firstDay) in [
    for (final brightness in Brightness.values) ...[
      (brightness, true, false),
      (brightness, false, true),
      (brightness, false, false),
    ],
  ]) {
    final scenario = availabilityOnly
        ? 'Disponibilidade e progresso em uma linha'
        : firstDay
        ? 'Primeiro dia com uma revisão programada e caderno vazio'
        : 'Trilha avança apenas ao cumprir a sessão';
    testWidgets('$scenario em $brightness', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 740);
      addTearDown(t.view.reset);
      final now = DateTime(2026, 12, 17, 9);
      var clock = now;
      const goal = Goal(
        id: 'g',
        exam: 'Concurso',
        levels: {'pt': SubjectLevel.medium},
      );
      final plan = SavedPlan(
        goalId: 'g',
        routine: (
          profile: StudyProfile(dailyMinutes: List.filled(7, 1440)),
          fixedWeekdays: const {},
          reviewOnly: false,
        ),
        startDate: planDay(now),
        blocks: [
          StudyCalendarBlock(
            date: planDay(now),
            startMinute: 0,
            minutes: 10,
            subjectKey: firstDay ? wholeExamKey : 'pt',
            activity: StudyActivity.review,
            topic: firstDay ? notebookTopic : 'Regência',
          ),
          StudyCalendarBlock(
            date: planDay(now),
            startMinute: 10,
            minutes: 55,
            subjectKey: 'pt',
            activity: StudyActivity.questions,
            topic: 'Crase',
          ),
        ],
        nextCursor: 0,
      );
      PracticeQuestion question(String id, String topic) => PracticeQuestion(
        id: id,
        createdAt: now,
        updatedAt: now,
        subjectKey: 'pt',
        subjectLabel: 'Português',
        topic: topic,
        bookmarked: false,
        payload:
            '{"prompt":"Vamos praticar?","options":{"A":"Sim"},"answer":"A"}',
      );
      final yesterday = now.subtract(const Duration(days: 1));
      final deliveries = <List<PracticeSubmission>>[];
      var stored = '';
      final registry = ActionRegistry()
        ..register(
          AppAction<Goal, PlanHistory>(
            name: 'plan.read',
            validate: (_) => [],
            execute: (_) => ActionSuccess((windows: [plan], revision: 0)),
          ),
        )
        ..register(
          AppAction<PlanSave, PlanHistory>(
            name: 'plan.save',
            validate: (_) => [],
            execute: (change) =>
                ActionSuccess((windows: [change.plan], revision: 1)),
          ),
        )
        ..register(
          AppAction<bool, PracticeSnapshot>(
            name: 'practice.open',
            validate: (_) => [],
            execute: (_) => ActionSuccess(
              PracticeSnapshot(
                [
                  question('crase', 'Crase'),
                  question('crase2', 'Crase'),
                  question('regencia', 'Regência'),
                ],
                [
                  if (!firstDay)
                    PracticeAttempt(
                      id: 'ontem',
                      createdAt: yesterday,
                      updatedAt: yesterday,
                      questionId: 'regencia',
                      selected: 'B',
                      expected: 'A',
                      mode: 'practice',
                      answeredMillis: yesterday.millisecondsSinceEpoch,
                      guessed: false,
                    ),
                ],
              ),
            ),
          ),
        )
        ..register(
          AppAction<List<PracticeSubmission>, List<bool>>(
            name: 'practice.submit_round',
            validate: (_) => [],
            execute: (answers) {
              deliveries.add(answers);
              return ActionSuccess([for (final _ in answers) true]);
            },
          ),
        )
        ..register(
          AppAction<String, String>(
            name: 'study.select',
            validate: (_) => [],
            execute: (value) => ActionSuccess(stored = value),
          ),
        );
      final session = Session(
        registry,
        () => clock,
        Random(1),
        () => fail('Gravação inesperada'),
      );
      final goals = GoalController(registry, const _Goals(goal));
      await goals.load();
      await session.planner.load(goal);
      final tab = ValueNotifier(StudyTab.hoje);
      addTearDown(tab.dispose);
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
              home: Scaffold(
                body: ValueListenableBuilder(
                  valueListenable: tab,
                  builder: (_, value, _) => studyView(value),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String name) async {
        final target = find.text(name);
        if (target.evaluate().isEmpty) {
          await t.scrollUntilVisible(
            target,
            180,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      const first = 'Começar sessão 1 de 2';
      if (firstDay) {
        const guidance =
            'Ainda não há o que revisar. Comece pelas questões de hoje.';
        expect(find.text('Abrir revisão'), findsNothing);
        await tap('Começar por aqui');
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Questões · Português'),
          ),
          findsOneWidget,
        );
        expect(find.byType(BankPracticeScreen), findsNothing);
        await tap('Voltar');
        await t.scrollUntilVisible(
          find.text(guidance),
          210,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Caderno de erros'), findsNothing);
        tab.value = StudyTab.plano;
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.text(guidance),
          210,
          scrollable: find.byType(Scrollable).first,
        );
        final practice = find.text('Questões · Português');
        await t.scrollUntilVisible(
          practice,
          210,
          scrollable: find.byType(Scrollable).first,
        );
        expect(practice, findsOneWidget);
        expect(find.text('Caderno de erros'), findsNothing);
        return;
      }
      if (availabilityOnly) {
        await t.scrollUntilVisible(find.text(first), 210);
        expect(
          find.text('24 h disponíveis · 0 min de 1 h 5 min concluídos'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Nenhuma atividade concluída'),
          findsNothing,
        );
        return;
      }

      expect(find.text('Abrir revisão'), findsNothing);
      expect(find.textContaining('primeira atividade de hoje'), findsOneWidget);
      await tap('Começar por aqui');
      expect(find.textContaining('50 min de tempo total'), findsOneWidget);
      await tap('Voltar');
      expect(find.text(first), findsOneWidget);
      expect(deliveries, isEmpty);

      final blockKey = trailBlockKey(
        planKey(goal),
        plan.blocks.singleWhere((b) => b.activity == StudyActivity.questions),
      );
      Future<void> deliver(
        String label,
        int minutes, {
        required int answers,
        Duration elapsed = Duration.zero,
        String? feedback,
      }) async {
        await tap(label);
        expect(
          find.textContaining('$minutes min de tempo total'),
          findsOneWidget,
        );
        await tap('Iniciar treino');
        final player = find.byType(QuestionPlayerScreen);
        final round = t.widget<QuestionPlayerScreen>(player).round;
        expect(
          ModalRoute.of(t.element(player))!.transitionDuration,
          Duration.zero,
        );
        expect(round.deadline, clock.add(Duration(minutes: minutes)));
        expect(round.entries.map((entry) => entry.question.topic), [
          'Crase',
          'Crase',
        ]);
        for (var i = 0; i < answers; i++) {
          if (i > 0) await tap('Próxima');
          await tap('Sim');
        }
        clock = clock.add(elapsed);
        await tap('Entregar rodada');
        if (answers < round.entries.length) await tap('Entregar mesmo assim');
        expect(find.text('Resultado'), findsOneWidget);
        if (feedback != null) {
          await t.scrollUntilVisible(find.text(feedback), 120);
          expect(find.text(feedback), findsOneWidget);
        }
        await tap('Trocar conteúdo');
      }

      await deliver(
        first,
        50,
        answers: 1,
        elapsed: const Duration(minutes: 39, seconds: 59),
        feedback:
            'A sessão ainda não contou. '
            'Falta responder 1 questão ou usar mais 00:01 do tempo da sessão.',
      );
      expect(session.completedTrailSessions(now, blockKey), 0);
      expect(session.planner.revision, 0);
      await deliver(first, 50, answers: 2);
      final progress = find.byWidgetPredicate(
        (widget) =>
            widget is LinearProgressIndicator &&
            widget.semanticsLabel == 'Plano de hoje',
      );
      expect(t.widget<LinearProgressIndicator>(progress).value, 50 / 65);
      final restored = Session(registry, () => now, Random(1), () {})
        ..restore(null, stored, null);
      addTearDown(restored.dispose);
      expect(restored.completedTrailSessions(planDay(now), blockKey), 1);
      expect(session.planner.revision, 0);
      await deliver(
        'Começar sessão 2 de 2',
        5,
        answers: 0,
        elapsed: const Duration(minutes: 4),
      );
      expect(deliveries.map((answers) => answers.length), [1, 2]);
      expect(
        session.planner
            .onDay(now)
            .singleWhere((b) => b.activity == StudyActivity.questions)
            .state,
        CalendarBlockState.completed,
      );
      expect(session.planner.revision, 1);
      await t.scrollUntilVisible(
        find.text('Abrir revisão'),
        -210,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining(
          'Português · Regência. Ontem, você acertou 0 de 1 questão',
        ),
        findsOneWidget,
      );
      await tap('Abrir revisão');
      final review = t.widget<BankPracticeScreen>(
        find.byType(BankPracticeScreen),
      );
      expect(review.initialTopic, 'Regência');
      expect(review.initialSubject, 'pt');
      await t.pageBack();
      await t.pumpAndSettle();

      tab.value = StudyTab.plano;
      await t.pumpAndSettle();
      final practice = find.text('Questões · Português');
      final scheduledReview = find.text('Revisão · Português');
      await t.scrollUntilVisible(
        practice,
        210,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        t.getTopLeft(practice).dy,
        lessThan(t.getTopLeft(scheduledReview).dy),
      );
      expect(t.takeException(), isNull);
    });
    if (availabilityOnly || firstDay) continue;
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
