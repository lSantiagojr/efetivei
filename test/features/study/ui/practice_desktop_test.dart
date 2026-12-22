import 'dart:math';

import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart' show PracticeAttempt;
import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/mock/domain/exam_paper.dart';
import 'package:efetivei/features/mock/ui/mock_hub_screen.dart';
import 'package:efetivei/features/mock/ui/mock_result_screen.dart';
import 'package:efetivei/features/mock/ui/mock_services.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/questions/domain/practice_queue.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Goals implements GoalSource {
  @override
  Future<Goal?> activeGoal() async => null;
  @override
  Future<bool> onboardingSeen() async => true;
  @override
  Future<List<SubjectOption>> subjects() async => const [
    SubjectOption('pt', 'Português'),
  ];
}

void main() {
  for (final (width, height, hasData) in [
    (400.0, 900.0, false),
    (1024.0, 768.0, false),
    (1024.0, 768.0, true),
    (1366.0, 768.0, false),
    (1366.0, 768.0, true),
    (1366.0, 1080.0, false),
    (1920.0, 768.0, false),
    (1920.0, 1080.0, true),
  ]) {
    testWidgets(
      'Praticar e páginas internas em ${width.toInt()} × ${height.toInt()} dp (dados: $hasData)',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, height);
        addTearDown(t.view.reset);
        final now = DateTime(2026);
        final registry = ActionRegistry()
          ..register(
            AppAction<bool, PracticeSnapshot>(
              name: 'practice.open',
              validate: (_) => const [],
              execute: (_) => ActionSuccess(
                PracticeSnapshot(
                  [
                    PracticeQuestion(
                      id: 'q',
                      createdAt: now,
                      updatedAt: now,
                      subjectKey: 'pt',
                      subjectLabel: 'Português',
                      topic: 'Crase',
                      bookmarked: hasData,
                      payload: '{"prompt":"Questão","options":{"A":"Sim"},"answer":"A"}',
                    ),
                  ],
                  [
                    if (hasData)
                      PracticeAttempt(
                        id: 'a',
                        createdAt: now,
                        updatedAt: now,
                        questionId: 'q',
                        selected: 'A',
                        expected: 'B',
                        mode: 'practice',
                        answeredMillis: now.millisecondsSinceEpoch,
                        guessed: false,
                      ),
                  ],
                ),
              ),
            ),
          )
          ..register(
            AppAction<bool, List<MockSession>>(
              name: 'mock.list',
              validate: (_) => const [],
              execute: (_) => const ActionSuccess([]),
            ),
          );
        final session = Session(registry, () => now, Random(1), () {});
        final goals = GoalController(registry, _Goals());
        addTearDown(session.dispose);
        addTearDown(goals.dispose);

        Future<void> open(Widget child) async {
          await t.pumpWidget(
            GoalScope(
              goals: goals,
              child: StudyScope(
                session: session,
                child: MaterialApp(
                  key: UniqueKey(),
                  home: Scaffold(
                    body: Align(
                      alignment: Alignment.topRight,
                      child: SizedBox(
                        width:
                            width -
                            (width >= 1600
                                ? 264
                                : width >= 1200
                                ? 232
                                : width >= 960
                                ? 80
                                : 0),
                        child: SizedBox.expand(child: child),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
        }

        void check(String title) {
          expect(find.text(title), findsWidgets);
          expect(
            find.byType(DesktopPage),
            width >= 960 ? findsOneWidget : findsNothing,
          );
          expect(t.takeException(), isNull);
        }

        Future<void> tap(String label) async {
          final target = find.text(label);
          if (target.evaluate().isEmpty) {
            await t.scrollUntilVisible(
              target,
              200,
              scrollable: find.byType(Scrollable).first,
            );
          }
          await t.ensureVisible(target.last);
          await t.tap(target.last);
          await t.pumpAndSettle();
        }

        await open(studyView(StudyTab.praticar));
        check('Praticar');
        if (width >= 960) {
          expect(
            find.text(
              hasData ? 'Escolher o que estudar' : 'Seu primeiro treino',
            ),
            findsOneWidget,
          );
          expect(find.text('Trazer do assistente'), findsOneWidget);
          if (height >= 900) expect(find.text('Treino rápido'), findsOneWidget);
        } else {
          expect(find.text('Seu primeiro treino'), findsNothing);
        }
        if (width == 1366 && !hasData) {
          await tap('Seu primeiro treino');
          check('Matérias e assuntos');
          await tap('Tudo');
          await tap('Usar seleção');
          check('Treino');
          expect(
            t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '5')).selected,
            isTrue,
          );
          await open(studyView(StudyTab.praticar));
          if (height >= 900) {
            await tap('Treino rápido');
            check('Matérias e assuntos');
            await tap('Tudo');
            await tap('Usar seleção');
            check('Treino');
            expect(
              t
                  .widget<ChoiceChip>(
                    find.widgetWithText(ChoiceChip, 'Corrigir no final'),
                  )
                  .selected,
              isTrue,
            );
            expect(
              find.widgetWithText(TextFormField, 'Minutos'),
              findsOneWidget,
            );
            await open(studyView(StudyTab.praticar));
          }
        }
        await tap('Flashcards');
        check('Flashcards');
        await open(studyView(StudyTab.praticar));
        await tap('Estudo livre');
        check('Estudo livre');
        await open(studyView(StudyTab.praticar));
        await tap('Redação');
        check('Oficina de redação');
        await tap('Complete o texto');
        check('Complete o texto');
        await open(studyView(StudyTab.praticar));
        await tap('Redação');
        await tap('Sortear tema');
        check('Redação individual');
        for (final (mode, title) in [
          ('practice', 'Treino'),
          ('errors', 'Caderno de erros'),
          ('favorites', 'Favoritas'),
        ]) {
          await open(BankPracticeScreen(mode: mode));
          check(title);
          if (width >= 960 && hasData && mode != 'practice') {
            expect(find.text('Questões da seleção'), findsOneWidget);
            expect(find.text('Questão'), findsOneWidget);
          }
        }
        await open(const BankPracticeScreen(pickFirst: true));
        check('Matérias e assuntos');
        await tap('Usar seleção');
        check('Treino');
        if (width >= 960) {
          await open(const BankPracticeScreen(historyOnly: true));
          check('Histórico de respostas');
        }
        await open(
          MockHubScreen(
            initial: MockKind.real,
            services: MockServices(
              loadCatalog: ([_]) async => ExamCatalog.empty,
              loadPapers: () async => '[]',
            ),
          ),
        );
        check('Simulado');
        if (width >= 960) {
          ExamPaper paper(int year, String board) => ExamPaper(
            id: '$year',
            title: 'Prova $year',
            agency: 'Órgão',
            role: 'Fiscal',
            year: year,
            board: board,
            minutes: 60,
            source: 'Acervo',
            blocks: const [MockBlock('Gerais')],
            items: const [(questionId: 'q', block: 0, annulled: null)],
          );
          await open(
            MockHubScreen(
              initial: MockKind.real,
              services: MockServices(
                loadCatalog: ([_]) async => ExamCatalog.empty,
                loadPapers: () async => '',
                decode: (_) => [paper(2024, 'Banca A'), paper(2025, 'Banca B')],
              ),
            ),
          );
          check('Simulado');
          expect(find.text('Prova 2024'), findsWidgets);
          expect(find.text('Prova 2025'), findsWidgets);
          await tap('Todos os anos');
          await tap('2025');
          expect(find.text('Prova 2024'), findsNothing);
          expect(find.text('Prova 2025'), findsWidgets);
          expect(t.takeException(), isNull);
        }
        await open(
          MockResultScreen(
            session: MockSession(
              id: 'm',
              kind: MockKind.mini,
              title: 'Teste',
              limitSeconds: 600,
              elapsedSeconds: 60,
              blocks: const [MockBlock('Gerais')],
              entries: [
                MockEntry(
                  position: 0,
                  item: const MockItem(
                    subjectKey: 'pt',
                    block: 0,
                    questionId: 'q',
                    expected: 'A',
                  ),
                ),
              ],
              startedAt: now,
              finishedAt: now,
            ),
          ),
        );
        check('Resultado · Teste');
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
