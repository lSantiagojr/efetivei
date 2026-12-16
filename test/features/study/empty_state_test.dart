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

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GoalScope(
        goals: GoalController(registry, _NoGoal()),
        child: StudyScope(
          session: session,
          child: MaterialApp(home: Scaffold(body: studyView(StudyTab.salas))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('salas começam vazias, sem amigos nem encontros', (tester) async {
    await open(tester);
    expect(find.text('● AO VIVO'), findsNothing);
    expect(find.text('Nenhum encontro agendado.'), findsOneWidget);
    expect(find.text('Você ainda não criou nenhuma sala.'), findsOneWidget);
    expect(find.text('Você ainda não adicionou amigos.'), findsOneWidget);
  });

  testWidgets('rodada usa o banco e o resultado conta só quem respondeu', (
    tester,
  ) async {
    session.rooms.add(Room('Minha sala', t, code: 'ABC234', active: true));
    await open(tester);
    await tester.tap(find.text('Entrar na sala'));
    await tester.pumpAndSettle();
    expect(find.text('Ninguém mais entrou nesta sala.'), findsOneWidget);
    await tester.tap(find.text('Entrar na rodada'));
    await tester.pumpAndSettle();
    expect(find.text('Questão 1 de 6'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.text('Certa'));
      await tester.pump();
      await tester.tap(find.text('Confirmar resposta'));
      await tester.pump();
      await tester.tap(
        find.text(i == 5 ? 'Encerrar rodada' : 'Avançar questão'),
      );
      await tester.pump();
    }
    expect(find.text('6 de 6 acertos'), findsOneWidget);
  });

  testWidgets('código errado avisa e código certo abre a sala', (tester) async {
    session.rooms.add(Room('Minha sala', t, code: 'ABC234'));
    await open(tester);
    await tester.tap(find.text('Inserir código'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('zzzzzz');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(
      find.text('Nenhuma sala com esse código neste aparelho.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), ' abc234 ');
    await tester.tap(find.byTooltip('Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Código · ABC234'), findsOneWidget);
  });

  testWidgets('ao avançar a rodada, a questão nova começa do topo', (
    tester,
  ) async {
    final room = Room('Minha sala', t, code: 'ABC234', active: true);
    session.rooms.add(room);
    await open(tester);
    await tester.tap(find.text('Entrar na sala'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrar na rodada'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(500, 400);
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position;
    room.selected = 'A';
    room.confirm(t);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump(const Duration(milliseconds: 600));
    expect(position.pixels, greaterThan(0));
    await tester.tap(find.text('Avançar questão'));
    await tester.pumpAndSettle();
    expect(room.index, 1);
    expect(position.pixels, 0);
  });

  test('tempo de hoje soma só o que foi cronometrado hoje', () {
    var now = DateTime(2026, 12, 14, 20);
    final s = Session(registry, () => now, Random(1), () {});
    expect(s.minutesToday, 0);
    void study(int minutes) {
      s.resumeFree();
      now = now.add(Duration(minutes: minutes));
      s.finishFree();
    }

    study(30);
    now = DateTime(2026, 12, 15, 8);
    expect(s.minutesToday, 0);
    study(12);
    expect(s.minutesToday, 12);
    expect(s.studyTotals, {'pt': 42 * 60});
  });
}
