import 'dart:convert';
import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/goal/domain/goal_controller.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/mock/data/mock_store.dart';
import 'package:efetivei/features/mock/domain/exam_paper.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/mock/ui/mock_exam_screen.dart';
import 'package:efetivei/features/mock/ui/mock_hub_screen.dart';
import 'package:efetivei/features/mock/ui/mock_result_screen.dart';
import 'package:efetivei/features/mock/ui/mock_services.dart';
import 'package:efetivei/features/mock/ui/widgets/exam_text.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/questions/domain/practice_queue.dart';
import 'package:efetivei/features/questions/ui/widgets/desktop_question_layout.dart';
import 'package:efetivei/features/questions/ui/question_map.dart';
import 'package:efetivei/features/questions/ui/tools/question_tools_panel.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/study_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class _GoalSource implements GoalSource {
  @override
  Future<Goal?> activeGoal() async => null;
  @override
  Future<List<SubjectOption>> subjects() async => const [];
  @override
  Future<bool> onboardingSeen() async => true;
}

class _EmptyAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    throw FlutterError('Asset indisponível: $key');
  }
}

/// Guarda o que as ações reais gravariam, sem banco.
class _Fake {
  _Fake({
    int limit = 600,
    int count = 3,
    this.withAnnulled = false,
    this.variedSubjects = false,
  }) {
    session = MockSession(
      id: 'm1',
      kind: MockKind.mini,
      title: 'Mini teste',
      limitSeconds: limit,
      elapsedSeconds: 0,
      blocks: const [MockBlock('Gerais', minimum: 2)],
      startedAt: DateTime(2026, 12, 15),
      entries: [
        for (var i = 0; i < count; i++)
          MockEntry(
            position: i,
            item: MockItem(
              subjectKey: variedSubjects ? 's${i % 10}' : 'pt',
              block: 0,
              questionId: 'q$i',
              expected: 'A',
            ),
          ),
        if (withAnnulled)
          MockEntry(
            position: count,
            item: const MockItem(
              subjectKey: 'pt',
              block: 0,
              content: {'prompt': 'Texto da anulada', 'options': {}},
            ),
          ),
      ],
    );
  }
  final bool withAnnulled, variedSubjects;
  late MockSession session;
  final saves = <MockSave>[];
  var finishes = 0;
  bool finishFails = false;
  int? failingSavePosition;

  List<PracticeQuestion> get questions => [
    for (var i = 0; i < session.entries.length; i++)
      PracticeQuestion(
        id: 'q$i',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        subjectKey: variedSubjects ? 's${i % 10}' : 'pt',
        subjectLabel: variedSubjects ? 'Matéria ${i % 10}' : 'Português',
        topic: 'Crase',
        bookmarked: false,
        payload: jsonEncode({
          'prompt': 'Enunciado $i com <u>trecho</u>',
          'source': 'Autoral',
          'options': {'A': 'Alfa $i', 'B': 'Beta $i'},
          'answer': 'A',
          'explanation': 'Comentário secreto $i',
        }),
      ),
  ];

  void register(ActionRegistry r) {
    r.register(
      AppAction<bool, PracticeSnapshot>(
        name: 'practice.open',
        validate: (_) => const [],
        execute: (_) async => ActionSuccess(PracticeSnapshot(questions, [])),
      ),
    );
    r.register(
      AppAction<MockSave, bool>(
        name: 'mock.save',
        validate: (_) => const [],
        execute: (s) async {
          saves.add(s);
          if (s.position == failingSavePosition) {
            return const ActionFailure(
              RuleError(code: 'disco', message: 'Falhou.'),
            );
          }
          final old = session;
          session = MockSession(
            id: old.id,
            kind: old.kind,
            title: old.title,
            limitSeconds: old.limitSeconds,
            elapsedSeconds: s.elapsed > old.elapsedSeconds
                ? s.elapsed
                : old.elapsedSeconds,
            blocks: old.blocks,
            startedAt: old.startedAt,
            entries: [
              for (final e in old.entries)
                e.position == s.position
                    ? MockEntry(
                        position: e.position,
                        item: e.item,
                        selected: s.selected,
                        guessed: s.guessed,
                        seconds: s.seconds,
                      )
                    : e,
            ],
          );
          return const ActionSuccess(true);
        },
      ),
    );
    r.register(
      AppAction<String, MockSession>(
        name: 'mock.finish',
        validate: (_) => const [],
        execute: (_) async {
          finishes++;
          if (finishFails) {
            return const ActionFailure(
              RuleError(code: 'disco', message: 'Falhou.'),
            );
          }
          final old = session;
          session = MockSession(
            id: old.id,
            kind: old.kind,
            title: old.title,
            limitSeconds: old.limitSeconds,
            elapsedSeconds: old.elapsedSeconds,
            blocks: old.blocks,
            startedAt: old.startedAt,
            entries: old.entries,
            finishedAt: DateTime(2026, 12, 15, 13),
          );
          return ActionSuccess(session);
        },
      ),
    );
    r.register(
      AppAction<String, bool>(
        name: 'mock.discard',
        validate: (_) => const [],
        execute: (_) async {
          discarded = true;
          return const ActionSuccess(true);
        },
      ),
    );
    r.register(
      AppAction<bool, List<MockSession>>(
        name: 'mock.list',
        validate: (_) => const [],
        execute: (_) async =>
            ActionSuccess(discarded ? <MockSession>[] : [session]),
      ),
    );
    r.register(
      AppAction<MockDraft, MockSession>(
        name: 'mock.start',
        validate: (_) => const [],
        execute: (_) async => ActionSuccess(session),
      ),
    );
  }

  bool discarded = false;
}

class _Harness {
  _Harness(this.fake) {
    fake.register(registry);
    session = Session(registry, () => now, Random(1), () {});
    goals = GoalController(registry, _GoalSource());
  }
  final _Fake fake;
  final registry = ActionRegistry();
  var now = DateTime(2026, 12, 15, 12);
  late final Session session;
  late final GoalController goals;
  final finished = <MockSession>[];

  Widget app(Widget home, {double scale = 1}) => StudyScope(
    session: session,
    child: GoalScope(
      goals: goals,
      child: MaterialApp(
        theme: ThemeData(
          appBarTheme: const AppBarTheme(
            titleTextStyle: TextStyle(
              fontSize: 20,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );

  Future<void> tick(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
  }
}

void small(WidgetTester tester, {double width = 320}) {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('mock composition at $width', (tester) async {
      small(tester, width: width);
      if (width >= 960) tester.view.physicalSize = Size(width, 768);
      final h = _Harness(_Fake());
      await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
      await tester.pumpAndSettle();
      expect(
        find.byType(DesktopQuestionLayout),
        width < 960 ? findsNothing : findsOneWidget,
      );
      if (width >= 960) {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(find.text('Alfa 1'), findsOneWidget);
        await tester.tap(find.byType(DropdownButton<QuestionMapState>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Respondida (1)'));
        await tester.pumpAndSettle();
        expect(find.text('2'), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final width in [1024.0, 1366.0, 1920.0]) {
    for (final count in [5, 20, 60, 120]) {
      testWidgets('desktop mock with $count items at $width', (tester) async {
        small(tester, width: width);
        tester.view.physicalSize = Size(width, 768);
        final h = _Harness(_Fake(count: count, variedSubjects: count != 20));
        await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
        await tester.pumpAndSettle();
        expect(find.byType(DesktopQuestionLayout), findsOneWidget);
        expect(find.text('1').hitTestable(), findsOneWidget);
        expect(find.text('2').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  for (final width in [1024.0, 1366.0, 1920.0]) {
    testWidgets('mock actions follow the card at $width', (tester) async {
      small(tester, width: width);
      tester.view.physicalSize = Size(width, 768);
      final h = _Harness(_Fake());
      await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
      await tester.pumpAndSettle();
      final next = find.text('Próxima');
      final reading = find.ancestor(
        of: next,
        matching: find.byType(SingleChildScrollView),
      );
      expect(reading, findsOneWidget);
      expect(
        find.descendant(of: reading, matching: find.text('Beta 0')),
        findsOneWidget,
      );
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).bottomNavigationBar,
        isNull,
      );
      expect(
        tester.getBottomLeft(find.text('Beta 0')).dy,
        lessThan(tester.getTopLeft(next).dy),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'desktop review discards exam notes and reveals errors only after delivery',
    (tester) async {
      small(tester, width: 1366);
      tester.view.physicalSize = const Size(1366, 768);
      final h = _Harness(_Fake());
      await tester.pumpWidget(
        h.app(
          MockExamScreen(session: h.fake.session, onFinished: h.finished.add),
        ),
      );
      await tester.pumpAndSettle();
      final title = tester.widget<Text>(find.text('Questão 1 de 3'));
      expect(
        title.style!.fontFamily,
        Theme.of(tester.element(find.text('Questão 1 de 3')))
            .textTheme
            .bodyLarge!
            .fontFamily,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Padding &&
              widget.padding == const EdgeInsets.all(16) &&
              widget.child is Stack,
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Errada'), findsNothing);
      await tester.tap(find.text('Ferramentas'));
      await tester.pumpAndSettle();
      expect(
        find.text('Some ao entregar a prova.').hitTestable(),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'Nota da prova');
      await tester.pump();
      final tools = tester
          .widget<QuestionToolsPanel>(find.byType(QuestionToolsPanel))
          .controller;
      tools
          .paperAt(0)
          .addStroke(SketchStroke(SketchBrush.pen, 0, 3, [Offset.zero]));
      await tester.pump();
      await tester.tap(find.byTooltip('Fechar ferramentas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finalizar prova'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finalizar'));
      await tester.pumpAndSettle();
      expect(h.finished, hasLength(1));
      expect(tools.noteAt(0), isEmpty);
      expect(tools.paperAt(0).strokes, isEmpty);
      expect(tools.pdf, isNull);
      await tester.tap(find.text('Rever correção'));
      await tester.pumpAndSettle();
      expect(find.text('Resposta incorreta'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Questão 1, errada')),
        findsOneWidget,
      );
      await tester.tap(find.text('Ferramentas'));
      await tester.pumpAndSettle();
      expect(find.text('Nota da prova'), findsNothing);
      expect(
        find.text('Disponível até sair da correção.').hitTestable(),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'Nota da correção');
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rever correção'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ferramentas'));
      await tester.pumpAndSettle();
      expect(find.text('Nota da prova'), findsNothing);
      expect(find.text('Nota da correção'), findsNothing);
      expect(h.finished, hasLength(1));
    },
  );

  testWidgets(
    'desktop preserves confirmed answers when changing or reopening',
    (tester) async {
      small(tester, width: 1366);
      final h = _Harness(_Fake());
      await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beta 0'));
      await tester.pumpAndSettle();
      expect(h.fake.saves, isEmpty);
      await tester.ensureVisible(find.text('Confirmar resposta'));
      await tester.tap(find.text('Confirmar resposta'));
      await tester.pumpAndSettle();
      expect(h.fake.session.entries.first.selected, 'B');
      final saves = h.fake.saves.length;
      await tester.ensureVisible(find.text('Beta 0'));
      await tester.tap(find.text('Beta 0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alfa 0'));
      await tester.pumpAndSettle();
      expect(h.fake.saves, hasLength(saves));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(h.fake.saves.every((save) => save.selected == 'B'), isTrue);
      await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
      await tester.pumpAndSettle();
      expect(find.text('Escolhida, falta confirmar'), findsNothing);
      expect(h.fake.session.entries.first.selected, 'B');
    },
  );

  for (final timedOut in [false, true]) {
    testWidgets(
      'desktop mock saves all pending on finish (timeout: $timedOut)',
      (tester) async {
        small(tester, width: 1366);
        final h = _Harness(_Fake(limit: 30));
        await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.pumpAndSettle();
        if (timedOut) {
          await h.tick(tester, 30);
        } else {
          await tester.tap(find.text('Finalizar prova'));
          await tester.pumpAndSettle();
          expect(find.text('Respondidas: 2'), findsOneWidget);
          await tester.tap(find.text('Finalizar'));
        }
        await tester.pumpAndSettle();
        expect(h.fake.finishes, 1);
        expect(h.fake.session.entries.map((entry) => entry.selected), [
          'A',
          'B',
          null,
        ]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('desktop finish retries pending saves before completing', (
    tester,
  ) async {
    small(tester, width: 1366);
    final h = _Harness(_Fake());
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    h.fake.failingSavePosition = 0;
    await tester.tap(find.text('Finalizar prova'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    expect(h.fake.finishes, 0);
    h.fake.failingSavePosition = null;
    await tester.tap(find.text('Finalizar prova'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    expect(h.fake.finishes, 1);
    expect(h.fake.session.entries.map((entry) => entry.selected), [
      'A',
      'B',
      null,
    ]);
  });

  testWidgets('desktop mock promotes pending only once when resized', (
    tester,
  ) async {
    small(tester, width: 1366);
    final h = _Harness(_Fake());
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    expect(h.fake.saves, isEmpty);
    tester.view.physicalSize = const Size(400, 850);
    await tester.pumpAndSettle();
    expect(h.fake.saves.single.selected, 'A');
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    expect(h.fake.saves, hasLength(1));
    expect(find.text('Escolhida, falta confirmar'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('faz a prova, não mostra gabarito e finaliza com resumo', (
    tester,
  ) async {
    small(tester, width: 360);
    final h = _Harness(_Fake());
    await tester.pumpWidget(
      h.app(
        MockExamScreen(session: h.fake.session, onFinished: h.finished.add),
      ),
    );
    await tester.pumpAndSettle();

    final title = find.text('Questão 1 de 3');
    final paragraph = find.descendant(
      of: title,
      matching: find.byType(RichText),
    );
    expect(
      tester.renderObject<RenderParagraph>(paragraph).text.style?.decoration,
      TextDecoration.none,
    );
    expect(find.textContaining('Enunciado 0'), findsOneWidget);
    expect(find.textContaining('Comentário secreto'), findsNothing);
    expect(find.textContaining('Gabarito'), findsNothing);

    final previous = find.widgetWithText(OutlinedButton, 'Anterior');
    final next = find.widgetWithText(OutlinedButton, 'Próxima');
    expect(tester.widget<OutlinedButton>(previous).onPressed, isNull);
    expect(tester.getSize(previous), tester.getSize(next));
    expect(tester.getTopLeft(previous).dy, tester.getTopLeft(next).dy);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
    expect(find.textContaining('O plano trata'), findsNothing);
    await tester.tap(find.text('Alfa 0'));
    await tester.pump();
    expect(h.fake.saves.last.selected, 'A');
    await tester.tap(find.text('Chutei'));
    await tester.pump();
    expect(h.fake.saves.last.guessed, isTrue);

    // marcar de novo desmarca, e o chute some junto
    await tester.tap(find.text('Alfa 0'));
    await tester.pump();
    expect(h.fake.saves.last.selected, isNull);
    expect(h.fake.saves.last.guessed, isFalse);
    await tester.tap(find.text('Alfa 0'));
    await tester.pump();

    await tester.tap(find.text('Próxima'));
    await tester.pump();
    expect(find.text('Questão 2 de 3'), findsOneWidget);
    await tester.tap(find.text('Beta 1'));
    await tester.pump();

    await tester.ensureVisible(find.text('Finalizar prova'));
    await tester.tap(find.text('Finalizar prova'));
    await tester.pumpAndSettle();
    expect(find.text('Respondidas: 2'), findsOneWidget);
    expect(find.text('Em branco: 1'), findsOneWidget);
    expect(find.text('Questões: 3'), findsOneWidget);
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();

    expect(find.text('1 de 3 acertos'), findsOneWidget);
    expect(h.fake.finishes, 1);
    expect(h.finished.length, 1);
    await tester.scrollUntilVisible(
      find.text('Revisar erros'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Revisar erros'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Comentário secreto 1'), findsOneWidget);
    expect(find.textContaining('Gabarito: A'), findsWidgets);
    expect(find.textContaining('Sua resposta: B'), findsOneWidget);
  });

  testWidgets('fechar no meio e voltar mantém o mesmo tempo', (tester) async {
    small(tester, width: 360);
    final h = _Harness(_Fake());
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alfa 0'));
    await tester.pump();
    await tester.tap(find.text('Próxima'));
    await tester.pump();
    await h.tick(tester, 40);
    expect(find.text('09:20'), findsOneWidget);

    await tester.pumpWidget(h.app(const SizedBox()));
    await tester.pumpAndSettle();
    expect(h.fake.session.elapsedSeconds, 40);

    // Horas depois, a prova reaberta não perdeu nem ganhou tempo.
    h.now = h.now.add(const Duration(hours: 5));
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    expect(find.text('Questão 2 de 3'), findsOneWidget);
    expect(find.text('09:20'), findsOneWidget);
    await h.tick(tester, 5);
    expect(find.text('09:15'), findsOneWidget);
  });

  testWidgets('salva a cada 15 s e ao ir para segundo plano', (tester) async {
    small(tester, width: 360);
    final h = _Harness(_Fake());
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    await h.tick(tester, 14);
    expect(h.fake.saves, isEmpty);
    await h.tick(tester, 1);
    expect(h.fake.saves.single.elapsed, 15);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    final count = h.fake.saves.length;
    expect(count, 2);
    // Em segundo plano o relógio para.
    h.now = h.now.add(const Duration(minutes: 3));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await h.tick(tester, 1);
    expect(find.text('09:44'), findsOneWidget);
  });

  testWidgets('se finalizar falha no fim do tempo, trava e espera o toque', (
    tester,
  ) async {
    small(tester, width: 360);
    final h = _Harness(_Fake(limit: 30)..finishFails = true);
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    await h.tick(tester, 40);
    expect(h.fake.finishes, 1);
    await tester.tap(find.text('Alfa 0'));
    await tester.pump();
    expect(h.fake.session.entries.first.selected, isNull);
    h.fake.finishFails = false;
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await tester.ensureVisible(find.text('Finalizar prova'));
    await tester.tap(find.text('Finalizar prova'));
    await tester.pumpAndSettle();
    expect(h.fake.finishes, 2);
    expect(h.fake.session.elapsedSeconds, 30);
    expect(find.textContaining('O tempo acabou'), findsOneWidget);
  });

  testWidgets('tempo esgotado finaliza sozinho', (tester) async {
    small(tester, width: 360);
    final h = _Harness(_Fake(limit: 30));
    await tester.pumpWidget(
      h.app(
        MockExamScreen(session: h.fake.session, onFinished: h.finished.add),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alfa 0'));
    await tester.pump();
    await h.tick(tester, 30);
    await tester.pumpAndSettle();
    expect(h.fake.finishes, 1);
    expect(find.textContaining('O tempo acabou'), findsOneWidget);
    expect(find.text('1 de 3 acertos'), findsOneWidget);
    expect(h.finished.length, 1);
  });

  testWidgets(
    'tempo esgotado com a grade aberta troca a prova pelo resultado',
    (tester) async {
      small(tester, width: 360);
      final h = _Harness(_Fake(limit: 30));
      await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ver todas as questões'));
      await tester.pumpAndSettle();
      await h.tick(tester, 30);
      await tester.pumpAndSettle();
      expect(find.textContaining('O tempo acabou'), findsOneWidget);
      expect(find.byType(MockExamScreen, skipOffstage: false), findsNothing);
    },
  );

  testWidgets('grade de números mostra respondida, branco e chute', (
    tester,
  ) async {
    small(tester, width: 360);
    final h = _Harness(_Fake());
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alfa 0'));
    await tester.pump();
    await tester.tap(find.text('Chutei'));
    await tester.pump();
    await tester.tap(find.byTooltip('Ver todas as questões'));
    await tester.pumpAndSettle();
    Finder inSheet(Finder f) =>
        find.descendant(of: find.byType(BottomSheet), matching: f);
    // legenda (1) + questão 1 marcada como chute (1)
    expect(inSheet(find.byIcon(Icons.help_outline)), findsNWidgets(2));
    // legenda + duas em branco
    expect(inSheet(find.byIcon(Icons.crop_square)), findsNWidgets(3));
    await tester.tap(inSheet(find.text('3')));
    await tester.pumpAndSettle();
    expect(find.text('Questão 3 de 3'), findsOneWidget);
  });

  testWidgets('320 dp com fonte 2x não estoura na prova nem no resultado', (
    tester,
  ) async {
    small(tester);
    final h = _Harness(_Fake(withAnnulled: true));
    await tester.pumpWidget(
      h.app(MockExamScreen(session: h.fake.session), scale: 2),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Ver todas as questões'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Finalizar prova'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Finalizar prova'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Finalizar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Resultado'), findsWidgets);
    expect(find.textContaining('Anuladas'), findsNothing);
    await tester.scrollUntilVisible(
      find.textContaining('Anuladas'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('botões principais têm pelo menos 48 dp', (tester) async {
    small(tester, width: 360);
    final h = _Harness(_Fake());
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    for (final label in ['Próxima', 'Anterior', 'Alfa 0']) {
      final box = tester.getSize(
        find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(box.height, greaterThanOrEqualTo(48), reason: label);
    }
  });

  group('hub', () {
    MockDraft draft() => const MockDraft(
      kind: MockKind.mini,
      title: 'Mini do app',
      minutes: 90,
      blocks: [MockBlock('Gerais', minimum: 1)],
      items: [
        MockItem(subjectKey: 'pt', block: 0, questionId: 'q0', expected: 'A'),
      ],
      notices: ['Duração estimada.'],
    );

    MockServices services({
      List<ExamPaper> papers = const [],
      MockDraft? Function(ExamPaper, PracticeSnapshot, {Goal? goal})? real,
    }) => MockServices(
      build: ({
        required kind,
        required goal,
        required subjects,
        required bank,
        required catalog,
        required seed,
        minutes,
      }) => draft(),
      suggest: ({
        required goal,
        required subjects,
        required bank,
        required history,
        required today,
      }) => (kind: MockKind.weak, reason: 'Você errou muito Crase.'),
      decode: (_) => papers,
      paperToDraft: real ?? (_, _, {goal}) => draft(),
      loadCatalog: ([_]) async => ExamCatalog.empty,
      loadPapers: () async => '{}',
    );

    ExamPaper paper() => const ExamPaper(
      id: 'p1',
      title: 'Prova de Fiscal',
      agency: 'Prefeitura X',
      role: 'Fiscal',
      year: 2024,
      board: 'CETREDE',
      minutes: 240,
      source: 'url',
      blocks: [MockBlock('Gerais')],
      items: [],
    );

    final goal = const Goal(
      exam: 'Concurso',
      levels: {'pt': SubjectLevel.medium},
    );

    testWidgets('matéria criada pela pessoa é ligada ao banco pelo nome', (
      tester,
    ) async {
      final h = _Harness(_Fake());
      h.goals
        ..goal = const Goal(
          exam: 'Edital lido',
          levels: {'minha-1': SubjectLevel.medium},
        )
        ..subjects = const [SubjectOption('minha-1', 'Língua Portuguesa')];
      h.fake.discarded = true;
      Map<String, List<String>>? received;
      await tester.pumpWidget(
        h.app(
          MockHubScreen(
            services: MockServices(
              build:
                  ({
                    required kind,
                    required goal,
                    required subjects,
                    required bank,
                    required catalog,
                    required seed,
                    minutes,
                  }) {
                    received = subjects;
                    return draft();
                  },
              loadCatalog: ([_]) async => ExamCatalog(
                version: 1,
                areas: const [],
                subjects: const [CatalogSubject('pt', 'Língua Portuguesa', [])],
                exams: [],
              ),
              loadPapers: () async => '{}',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(received, {
        'minha-1': ['pt'],
      });
    });

    testWidgets('sugere o tipo com o motivo e mostra o que vem antes', (
      tester,
    ) async {
      small(tester);
      final h = _Harness(_Fake());
      h.goals.goal = goal;
      h.fake.discarded = true;
      await tester.pumpWidget(
        h.app(MockHubScreen(services: services()), scale: 2),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Simulado do app'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.scrollUntilVisible(
        find.text('Sugerido'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Sugerido'), findsOneWidget);
      expect(find.text('Você errou muito Crase.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Duração estimada.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 questões'), findsOneWidget);
      expect(find.text('Duração: 1 h 30 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('prova real sem nenhuma prova mostra estado vazio', (
      tester,
    ) async {
      small(tester);
      final h = _Harness(_Fake());
      h.fake.discarded = true;
      await tester.pumpWidget(
        h.app(MockHubScreen(initial: MockKind.real, services: services())),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Ainda não há provas reais'), findsOneWidget);
      final start = find.widgetWithText(FilledButton, 'Começar');
      await tester.ensureVisible(start);
      expect(tester.widget<FilledButton>(start).onPressed, isNull);
    });

    testWidgets('lista provas reais com órgão, cargo e ano', (tester) async {
      small(tester);
      final h = _Harness(_Fake());
      h.fake.discarded = true;
      await tester.pumpWidget(
        h.app(
          MockHubScreen(
            initial: MockKind.real,
            services: services(papers: [paper()]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Prova de Fiscal'), findsOneWidget);
      expect(find.text('Prefeitura X · Fiscal · 2024'), findsOneWidget);
    });

    testWidgets('prova aberta: continuar e descartar com confirmação', (
      tester,
    ) async {
      small(tester);
      final h = _Harness(_Fake());
      h.goals.goal = goal;
      await tester.pumpWidget(h.app(MockHubScreen(services: services())));
      await tester.pumpAndSettle();
      expect(find.text('Continuar'), findsOneWidget);
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Descartar o simulado?'), findsOneWidget);
      await tester.tap(find.text('Manter'));
      await tester.pumpAndSettle();
      expect(h.fake.discarded, isFalse);
      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
      await tester.pumpAndSettle();
      expect(h.fake.discarded, isTrue);
      expect(find.text('Continuar'), findsNothing);
    });

    testWidgets('começar abre a prova e o histórico abre o resultado', (
      tester,
    ) async {
      small(tester, width: 360);
      final h = _Harness(_Fake());
      h.goals.goal = goal;
      h.fake.discarded = true;
      await tester.pumpWidget(h.app(MockHubScreen(services: services())));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Começar'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Começar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Começar'));
      await tester.pumpAndSettle();
      expect(find.text('Questão 1 de 3'), findsOneWidget);
    });
  });

  group('ExamText', () {
    test('separa o trecho sublinhado do texto puro', () {
      final parts = ExamText.parse('a <u>b</u> c <u>d</u>');
      expect(parts.map((p) => (p.text, p.underlined)), [
        ('a ', false),
        ('b', true),
        (' c ', false),
        ('d', true),
      ]);
      expect(ExamText.parse('x <u>sem fim').single.underlined, isFalse);
    });

    testWidgets('sublinha só o marcado e mostra aviso sem a figura', (
      tester,
    ) async {
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _EmptyAssets(),
          child: const MaterialApp(
            home: Scaffold(
              body: ExamText('um <u>dois</u> três', figure: 'nao/existe.png'),
            ),
          ),
        ),
      );
      await tester.pump();
      final text = tester.widget<Text>(find.byType(Text).first);
      final spans = (text.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(spans[1].text, 'dois');
      expect(spans[1].style?.decoration, TextDecoration.underline);
      expect(spans[0].style?.decoration, isNull);
      expect(find.textContaining('Figura indisponível'), findsOneWidget);
    });
  });

  testWidgets('resultado: mínimo, chutes e anuladas, sem prometer aprovação', (
    tester,
  ) async {
    small(tester, width: 360);
    final h = _Harness(_Fake(withAnnulled: true));
    final base = h.fake.session;
    final done = MockSession(
      id: base.id,
      kind: MockKind.real,
      title: 'Prova X',
      limitSeconds: 600,
      elapsedSeconds: 125,
      blocks: base.blocks,
      startedAt: base.startedAt,
      finishedAt: DateTime(2026, 12, 15, 14),
      entries: [
        for (final (i, e) in base.entries.indexed)
          MockEntry(
            position: e.position,
            item: e.item,
            selected: i < 2 ? 'A' : null,
            guessed: i == 1,
            seconds: 10,
          ),
      ],
    );
    await tester.pumpWidget(h.app(MockResultScreen(session: done)));
    await tester.pumpAndSettle();
    expect(find.text('Prova real'), findsOneWidget);
    expect(find.text('2 de 3 acertos'), findsOneWidget);
    expect(
      find.textContaining('Mínimo de cada bloco atingido'),
      findsOneWidget,
    );
    expect(find.textContaining('não indica aprovação'), findsOneWidget);
    expect(find.text('Tempo: 02:05'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Anuladas: 1'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chutes: 1'), findsOneWidget);
    expect(find.text('Chutes certos: 1'), findsOneWidget);
    expect(find.text('Em branco: 1'), findsOneWidget);
    expect(find.text('Português · 2 de 3'), findsOneWidget);
  });

  testWidgets('atalho A–E só seleciona: repetir a letra mantém a resposta', (
    tester,
  ) async {
    small(tester, width: 1366);
    final h = _Harness(_Fake());
    await tester.pumpWidget(h.app(MockExamScreen(session: h.fake.session)));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    expect(find.text('Escolhida, falta confirmar'), findsOneWidget);
    expect(h.fake.saves, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(h.fake.saves.last.selected, 'A');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Alfa 1'), findsOneWidget);
  });
}
