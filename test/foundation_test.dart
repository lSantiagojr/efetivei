import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/actions/preferences.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/core/providers.dart';
import 'package:efetivei/features/account/domain/account.dart';
import 'package:efetivei/features/account/ui/account_screen.dart'
    show accountProvider;
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/goal/data/goal_repository.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'features/rooms/fake_room.dart';

class _ScheduledEssayRoom extends FakeRoom {
  _ScheduledEssayRoom() : super('exam', 'open');

  @override
  Json state(String user) => {
    ...super.state(user),
    'name': 'Oficina da turma',
    'starts_at': now.add(const Duration(days: 7)).toIso8601String(),
    'essay': {'mode': 'early', 'minutes': 60},
  };
}

class _GoogleAccount implements Account {
  @override
  String get email => 'google@example.com';
  @override
  String get name => 'Nome Google';
  @override
  String? get photoUrl => null;
  @override
  bool get googleEnabled => true;
  @override
  bool get codeEnabled => false;
  @override
  Stream<String?> get changes => const Stream.empty();
  @override
  Future<void> submit(LoginRequest request) async {}
}

class _FailingPreferences extends AppDatabase {
  _FailingPreferences([this.failedKey = 'study'])
    : super(NativeDatabase.memory());

  final String failedKey;

  @override
  Future<String?> readSetting(String key) async {
    if (key == failedKey) throw FormatException(failedKey);
    return super.readSetting(key);
  }
}

void main() {
  late AppDatabase store;
  setUp(() => store = AppDatabase(NativeDatabase.memory()));
  tearDown(() => store.close());

  Future<void> openApp(
    WidgetTester tester, {
    Account? account,
    SocialServer? server,
  }) async {
    await tester.runAsync(() => store.saveSetting('onboarding', 'done'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWithValue(store),
          accountProvider.overrideWithValue(account),
        ],
        child: Efetivei(server: server),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('temas mant?m identidade ao redimensionar sem cruzar 960 dp', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 900);
    addTearDown(tester.view.reset);
    await openApp(tester);
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    final desktop = app();
    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpAndSettle();
    expect(app().theme, same(desktop.theme));
    expect(app().darkTheme, same(desktop.darkTheme));

    tester.view.physicalSize = const Size(900, 900);
    await tester.pumpAndSettle();
    final mobile = app();
    expect(mobile.theme, isNot(same(desktop.theme)));
    expect(mobile.darkTheme, isNot(same(desktop.darkTheme)));
    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    expect(app().theme, same(mobile.theme));
    expect(app().darkTheme, same(mobile.darkTheme));
  });

  testWidgets(
    'perfil desktop restaura Nome mesmo quando o nome salvo ? igual',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1366, 900);
      addTearDown(tester.view.reset);
      await tester.runAsync(
        () => store.saveSetting('study', '{"name":"Nome Google"}'),
      );
      await openApp(tester, account: _GoogleAccount());
      await tester.tap(find.text('Minha conta'));
      await tester.pumpAndSettle();
      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Nome',
      );
      expect(
        tester.widget<TextField>(nameField).controller!.text,
        'Nome Google',
      );
      await tester.enterText(nameField, 'Rascunho');
      await tester.tap(find.text('Usar nome e foto do Google'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(nameField).controller!.text,
        'Nome Google',
      );
    },
  );

  testWidgets('BUG-034 confirma antes de substituir o perfil', (tester) async {
    await tester.runAsync(
      () => store.saveSetting('study', '{"name":"Meu nome"}'),
    );
    await openApp(tester, account: _GoogleAccount());
    await tester.tap(find.byTooltip('Abrir perfil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Rascunho');
    await tester.tap(find.text('Usar nome e foto do Google'));
    await tester.pumpAndSettle();
    expect(find.text('Usar perfil do Google?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Rascunho'), findsOneWidget);
    await tester.tap(find.text('Usar nome e foto do Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Abrir perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Nome Google'), findsWidgets);
  });

  testWidgets('BUG-035 falha do objetivo tem mensagem própria', (tester) async {
    final failing = _FailingPreferences('onboarding');
    addTearDown(failing.close);
    await tester.runAsync(() => failing.saveSetting('onboarding', 'done'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [storageProvider.overrideWithValue(failing)],
        child: const Efetivei(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Não foi possível carregar seu objetivo.'),
      findsOneWidget,
    );
    expect(
      find.text('Não foi possível acessar suas preferências.'),
      findsNothing,
    );
  });

  testWidgets('BUG-035 não adota a conta após falha nas preferências', (
    tester,
  ) async {
    final failing = _FailingPreferences();
    addTearDown(failing.close);
    await tester.runAsync(() => failing.saveSetting('onboarding', 'done'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWithValue(failing),
          accountProvider.overrideWithValue(_GoogleAccount()),
        ],
        child: const Efetivei(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Não foi possível acessar suas preferências.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Abrir perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Estudante'), findsWidgets);
  });

  for (final origin in [GoalOrigin.manual, GoalOrigin.general]) {
    testWidgets('BUG-030 objetivo $origin sem matéria', (tester) async {
      await tester.runAsync(
        () =>
            goalRegistry(GoalRepository(store, DateTime.now))
                .run('goal.save', Goal(exam: 'INSS', source: origin)),
      );
      await openApp(tester);
      await tester.tap(find.text('Praticar').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Flashcards'), 180);
      await tester.tap(find.text('Flashcards'));
      await tester.pumpAndSettle();
      if (origin == GoalOrigin.manual) {
        expect(find.textContaining('Ainda não há cartões'), findsOneWidget);
      } else {
        expect(find.textContaining('Cartão 1 de'), findsOneWidget);
      }
    });
  }

  testWidgets('BUG-031 oficina oferece acesso às salas existentes', (
    tester,
  ) async {
    final room = _ScheduledEssayRoom();
    addTearDown(room.events.close);
    await openApp(tester, server: FakeClient(room, 'b'));
    await tester.tap(find.text('Praticar').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Redação'), 180);
    await tester.tap(find.text('Redação'));
    await tester.pumpAndSettle();
    final access = find.text('Abrir Salas para acessar ou agendar');
    await tester.ensureVisible(access);
    await tester.tap(access);
    await tester.pumpAndSettle();
    expect(find.text('Oficina de redação'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Oficina da turma'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Oficina da turma'), findsOneWidget);
  });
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
