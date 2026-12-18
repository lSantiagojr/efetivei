import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/actions/preferences.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/core/providers.dart';
import 'package:efetivei/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late AppDatabase store;
  setUp(() => store = AppDatabase(NativeDatabase.memory()));
  tearDown(() => store.close());
  test('ação rejeita parâmetro inválido antes de gravar', () async {
    final actions = preferencesRegistry(store);
    for (final value in [null, 7, 'blue']) {
      expect(await actions.run('theme.select', value), isA<ActionFailure>());
    }
    expect(await store.readTheme(), isNull);
  });
  test('trocar tema mantém UUID e registro único', () async {
    final actions = preferencesRegistry(store);
    await actions.run('theme.select', 'dark');
    final row = await store.select(store.preferences).getSingle();
    expect(row.id.length, 36);
    expect(row.deletedAt, isNull);
    expect(await store.readTheme(), 'dark');
    await actions.run('theme.select', 'light');
    expect((await store.select(store.preferences).getSingle()).id, row.id);
    expect(await store.readTheme(), 'light');
  });
  test('registro rejeita duplicatas', () {
    final a = AppAction<int, int>(
      name: 'test.echo',
      validate: (_) => [],
      execute: ActionSuccess.new,
    );
    final r = ActionRegistry()..register(a);
    expect(() => r.register(a), throwsA(isA<DuplicateActionError>()));
  });
  for (final (width, hour, greeting) in [
    (320.0, 9, 'Bom dia!'),
    (320.0, 15, 'Boa tarde!'),
    (320.0, 21, 'Boa noite!'),
    (390.0, 9, 'Bom dia!'),
    (800.0, 9, 'Bom dia!'),
  ]) {
    testWidgets('abas e tema em ${width}dp às ${hour}h', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 830);
      addTearDown(tester.view.reset);
      if (width == 320) {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      // Primeiro acesso já concluído: este teste cobre as abas.
      await tester.runAsync(() => store.saveSetting('onboarding', 'done'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [storageProvider.overrideWithValue(store)],
          child: Efetivei(now: () => DateTime(2026, 12, 17, hour)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(greeting), findsOneWidget);
      expect(find.text('Hoje quero outra coisa'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Seu plano começa aqui'), 160);
      expect(find.text('Seu plano começa aqui'), findsOneWidget);
      final profile = find.byTooltip('Abrir perfil');
      await tester.scrollUntilVisible(profile, -160);
      await tester.pumpAndSettle();
      expect(profile.hitTestable(), findsOneWidget);
      await tester.tap(profile);
      await tester.pumpAndSettle();
      expect(find.text('Perfil'), findsOneWidget);
      await tester.ensureVisible(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      Navigator.of(tester.element(find.byType(Switch))).pop();
      await tester.pumpAndSettle();
      for (final name in ['Praticar', 'Plano', 'Salas', 'Hoje']) {
        await tester.tap(find.text(name).last);
        await tester.pumpAndSettle();
        expect(find.text(name), findsAtLeastNWidgets(2));
        if (name == 'Plano') {
          await tester.ensureVisible(find.text('Mensal'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Mensal'));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Mensal'))
                .selected,
            isTrue,
          );
        }
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('Plano').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Mensal'))
            .selected,
        isTrue,
      );
    });
  }
}
