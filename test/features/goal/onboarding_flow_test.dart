import 'package:drift/native.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/core/providers.dart';
import 'package:efetivei/features/goal/data/goal_repository.dart';
import 'package:efetivei/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late AppDatabase store;
  setUp(() => store = AppDatabase(NativeDatabase.memory()));
  tearDown(() => store.close());

  Future<void> open(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageProvider.overrideWithValue(store)],
        child: const Efetivei(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('primeiro acesso completo em ${width}dp', (tester) async {
      await open(tester, width);
      expect(find.text('Como podemos te chamar?'), findsOneWidget);
      expect(find.text('Etapa 1 de 3'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Ana');
      await tap(tester, find.text('Continuar'));

      expect(find.text('O que você vai estudar?'), findsOneWidget);
      final next = find.widgetWithText(FilledButton, 'Continuar');
      expect(tester.widget<FilledButton>(next).onPressed, isNull);
      // "sim" não é nome de concurso: o erro aparece embaixo do campo.
      await tester.enterText(find.widgetWithText(TextField, 'Concurso'), 'sim');
      await tap(tester, next);
      expect(find.text('Isso não parece um nome válido.'), findsOneWidget);
      expect(find.text('O que você vai estudar?'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Concurso'),
        'INSS',
      );
      await tap(tester, find.text('Cebraspe'));
      await tap(tester, find.text('Ainda sem edital'));
      await tap(tester, next);

      expect(find.text('Etapa 3 de 3'), findsOneWidget);
      await tap(tester, find.text('Informática'));
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Médio'))
            .selected,
        isTrue,
      );
      await tap(tester, find.text('Nunca estudei'));
      await tap(tester, find.text('Concluir'));
      expect(tester.takeException(), isNull);

      expect(find.text('Olá, Ana'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('INSS'), 200);
      expect(find.text('Ainda sem edital · Cebraspe'), findsOneWidget);
      final repo = GoalRepository(store, DateTime.now);
      final goal = (await tester.runAsync(repo.activeGoal))!;
      expect(goal.levels.keys, ['inf']);
      expect(await tester.runAsync(repo.onboardingSeen), isTrue);
    });

    testWidgets('pular leva ao convite em ${width}dp', (tester) async {
      await open(tester, width);
      await tap(tester, find.text('Pular por enquanto'));
      expect(find.text('Como podemos te chamar?'), findsNothing);
      await tester.scrollUntilVisible(find.text('Definir meu objetivo'), 200);
      expect(tester.takeException(), isNull);

      // O convite abre o formulário direto no objetivo, sem "Pular".
      await tap(tester, find.text('Definir meu objetivo'));
      expect(find.text('O que você vai estudar?'), findsOneWidget);
      expect(find.text('Pular por enquanto'), findsNothing);
    });
  }

  testWidgets('quem já passou pelo primeiro acesso vai direto à Home', (
    tester,
  ) async {
    await tester.runAsync(() => store.saveSetting('onboarding', 'skipped'));
    await open(tester, 390);
    expect(find.text('Como podemos te chamar?'), findsNothing);
    expect(find.text('Olá!'), findsOneWidget);
  });
}
