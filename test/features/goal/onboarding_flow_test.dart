import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:efetivei/features/study/ui/study_scope.dart';
import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/ui/onboarding_screen.dart';
import 'package:efetivei/features/goal/ui/goal_scope.dart';
import 'package:efetivei/features/edital/data/notice_service.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:drift/native.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/core/providers.dart';
import 'package:efetivei/features/goal/data/goal_repository.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Failure extends _Fake {
  _Failure(this.error);
  final String error;
  @override
  Future<List<String>> read(
    Uint8List bytes,
    void Function(int, int) progress,
  ) async {
    if (error == 'scan') return [''];
    if (error == 'outro') {
      return ['Outro documento com um pouco de texto em português.'];
    }
    return super.read(bytes, progress);
  }

  @override
  Future<Object?> analyze(String hash, String text) async {
    if (error == 'rede') throw const FormatException();
    return {'erro': error};
  }
}

class _Fake extends NoticeService {
  _Fake({this.includeExisting = false});

  final bool includeExisting;

  @override
  Future<Uint8List?> pick() async => Uint8List(4);
  @override
  Future<List<String>> read(
    Uint8List bytes,
    void Function(int, int) progress,
  ) async => [
    'Edital de concurso público inscrições órgão INSS cargo analista FGV',
  ];
  @override
  Future<Object?> analyze(String hash, String text) async => {
    'formato': 'efetivei-edital/1',
    'ehEdital': true,
    'orgao': 'INSS',
    'banca': 'FGV',
    'dataProva': '2027-09-01',
    'cargos': [
      {'nome': 'Técnico'},
      {
        'nome': 'Analista',
        'redacao': true,
        'duracaoMinutos': 240,
        'materias': [
          {
            'nome': 'Geografia',
            'topicos': ['Clima'],
          },
          if (includeExisting)
            {
              'nome': 'Português',
              'topicos': ['Sintaxe do período'],
            },
        ],
      },
    ],
  };
}

void main() {
  late AppDatabase store;
  setUpAll(bundledPractice);
  setUp(() => store = AppDatabase(NativeDatabase.memory()));
  tearDown(() => store.close());

  Future<void> open(
    WidgetTester tester,
    double width, [
    NoticeService? service,
  ]) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWithValue(store),
          serviceProvider.overrideWithValue(service ?? _Fake()),
          examCatalogProvider.overrideWith(
            (_) async => ExamCatalog(
              version: 1,
              areas: const [CatalogArea('bancaria', 'Bancária')],
              subjects: const [
                CatalogSubject(
                  'conhecimentos-bancarios',
                  'Conhecimentos bancários',
                  ['Crédito'],
                ),
              ],
              exams: const [
                CatalogExam(
                  id: 'bb',
                  agency: 'Banco do Brasil',
                  role: 'Escriturário',
                  area: 'bancaria',
                  boards: ['Cesgranrio'],
                  subjects: ['conhecimentos-bancarios'],
                ),
              ],
            ),
          ),
        ],
        child: Efetivei(now: () => DateTime(2026, 12, 17, 9)),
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

  Future<void> finishOnboarding(WidgetTester tester) async {
    final button = find.text('Concluir');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    final goals = GoalScope.of(tester.element(button));
    await tester.tap(button);
    // Os isolates do acervo precisam de tempo real, e as telas de frames.
    for (var i = 0; i < 200 && !goals.onboardingSeen; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.text('Não consegui montar seu cronograma. Tente de novo.'),
        findsNothing,
      );
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(goals.onboardingSeen, isTrue);
  }

  for (final (error, label) in [
    ('scan', 'Esse PDF é uma imagem'),
    ('outro', 'Isso não parece um edital'),
    ('limite', 'limite diário'),
    ('cota', 'cota de análises'),
    ('invalido', 'um edital válido'),
    ('rede', 'Sem conexão'),
  ]) {
    testWidgets('alternativas para $error', (tester) async {
      await open(tester, 320, _Failure(error));
      await tap(tester, find.text('Continuar'));
      await tap(tester, find.text('Tenho o edital (PDF)'));
      await tap(tester, find.text('Escolher PDF'));
      expect(find.textContaining(label), findsOneWidget);
      if (error == 'outro') await tap(tester, find.text('Seguir assim mesmo'));
      expect(find.text('Analisar com meu assistente'), findsOneWidget);
      if (error == 'cota') {
        const old =
            '{"formato":"efetivei-edital/1","ehEdital":true,"orgao":"INSS","cargos":[{"nome":"Analista"}]}';
        Object? clipboard = {'text': old};
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') clipboard = call.arguments;
            return call.method == 'Clipboard.getData' ? clipboard : null;
          },
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('efetivei/assistants'),
          (call) async => <String>[],
        );

        await tap(tester, find.text('Analisar com meu assistente'));
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Colar resposta'), findsOneWidget);
        final prompt = (clipboard as Map)['text'] as String;
        final nonce = RegExp(r'"pedido":"([^"]+)"')
            .firstMatch(prompt)!
            .group(1);
        await tap(tester, find.text('Colar resposta'));
        expect(find.text('Passo 6 de 6 · Revisão'), findsNothing);
        await Clipboard.setData(const ClipboardData(text: old));
        await tap(tester, find.text('Colar resposta'));
        expect(find.text('Passo 6 de 6 · Revisão'), findsNothing);
        await Clipboard.setData(
          ClipboardData(
            text: jsonEncode({...jsonDecode(old) as Map, 'pedido': nonce}),
          ),
        );
        await tap(tester, find.text('Colar resposta'));
        expect(find.text('Passo 6 de 6 · Revisão'), findsOneWidget);
      }
      await tap(tester, find.text('Pular por enquanto'));
    });
  }

  testWidgets('retorno do assistente exige resposta nova do pedido atual', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('efetivei/assistants');
    const response = {
      'formato': 'efetivei-edital/1',
      'ehEdital': true,
      'orgao': 'INSS',
      'cargos': [
        {'nome': 'Analista'},
      ],
    };
    var clipboard = jsonEncode({...response, 'pedido': 'anterior'});
    String? prompt;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return call.method == 'Clipboard.getData' ? {'text': clipboard} : null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'list') return ['ChatGPT'];
      prompt = call.arguments['prompt'] as String;
      expect(call.arguments['pdf'], isA<Uint8List>());
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(channel, null);
    });

    Future<void> resume() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    await open(tester, 390, _Failure('cota'));
    await tap(tester, find.text('Continuar'));
    await tap(tester, find.text('Tenho o edital (PDF)'));
    await tap(tester, find.text('Escolher PDF'));
    await tap(tester, find.text('Analisar com meu assistente'));
    await tap(tester, find.text('ChatGPT'));
    final nonce = RegExp(r'"pedido":"([^"]+)"').firstMatch(prompt!)!.group(1);
    await resume();
    expect(find.text('Passo 6 de 6 · Revisão'), findsNothing);
    clipboard = jsonEncode({...response, 'pedido': 'outro'});
    await resume();
    expect(find.text('Passo 6 de 6 · Revisão'), findsNothing);
    clipboard = jsonEncode({...response, 'pedido': nonce});
    await resume();
    expect(find.text('Passo 6 de 6 · Revisão'), findsOneWidget);
  });

  testWidgets('voltar da etapa de conhecimentos mantém as escolhas', (
    tester,
  ) async {
    await open(tester, 390);
    await tap(tester, find.text('Continuar'));
    await tap(tester, find.text('Tenho o edital (PDF)'));
    await tap(tester, find.text('Escolher PDF'));
    await tap(tester, find.text('Analista').first);
    await tap(tester, find.text('Continuar'));
    final geo = find.widgetWithText(CheckboxListTile, 'Geografia');
    final inf = find.widgetWithText(CheckboxListTile, 'Informática');
    await tester.scrollUntilVisible(geo, 250);
    expect(tester.widget<CheckboxListTile>(geo).value, isTrue);
    await tap(tester, geo);
    await tester.scrollUntilVisible(inf, -250);
    await tap(tester, inf);
    await tap(tester, find.text('Fácil'));
    await tap(tester, find.byTooltip('Voltar'));
    await tap(tester, find.text('Continuar'));
    await tester.scrollUntilVisible(inf, 250);
    expect(tester.widget<CheckboxListTile>(inf).value, isTrue);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Fácil'))
          .selected,
      isTrue,
    );
    await tester.scrollUntilVisible(geo, 250);
    expect(tester.widget<CheckboxListTile>(geo).value, isFalse);
    await tap(tester, find.text('Continuar'));
    await finishOnboarding(tester);
    final repo = GoalRepository(store, DateTime.now);
    expect((await tester.runAsync(repo.activeGoal))!.levels, {
      'inf': SubjectLevel.easy,
    });
  });

  testWidgets('pular descarta matérias e tópicos importados', (tester) async {
    await open(tester, 390, _Fake(includeExisting: true));
    final repo = GoalRepository(store, DateTime.now);
    final before = (await tester.runAsync(
      () => store.select(store.topics).get(),
    ))!;
    await tap(tester, find.text('Continuar'));
    await tap(tester, find.text('Tenho o edital (PDF)'));
    await tap(tester, find.text('Escolher PDF'));
    await tap(tester, find.text('Analista').first);
    await tap(tester, find.text('Continuar'));
    expect(find.text('Etapa 4 de 5'), findsOneWidget);
    await tap(tester, find.text('Pular por enquanto'));
    expect(await tester.runAsync(repo.activeGoal), isNull);
    expect(
      (await tester.runAsync(repo.subjects))!.map((s) => s.name),
      isNot(contains('Geografia')),
    );
    expect(
      await tester.runAsync(() => store.select(store.topics).get()),
      before,
    );
  });
  for (final width in [320.0, 390.0]) {
    testWidgets('catálogo em ${width}dp', (tester) async {
      await open(tester, width);
      await tap(tester, find.text('Continuar'));
      await tap(tester, find.text('Um concurso da lista'));
      await tester.enterText(find.byType(TextField), 'banco');
      await tester.pumpAndSettle();
      await tap(tester, find.textContaining('Banco do Brasil').first);
      await tap(tester, find.text('Continuar'));
      await tap(tester, find.text('Continuar'));
      await finishOnboarding(tester);
      final repo = GoalRepository(store, DateTime.now);
      final goal = (await tester.runAsync(repo.activeGoal))!;
      expect(goal.source, GoalOrigin.catalog);
      expect(goal.board, 'Cesgranrio');
      expect(goal.levels, contains('conhecimentos-bancarios'));
      expect((await tester.runAsync(repo.subjects))!.last.custom, isFalse);
    });
    testWidgets('só estudando em ${width}dp', (tester) async {
      await open(tester, width);
      await tap(tester, find.text('Continuar'));
      await tap(tester, find.text('Só estudando'));
      await tap(tester, find.text('Geral'));
      await tap(tester, find.text('Continuar'));
      await finishOnboarding(tester);
      final goal = (await tester.runAsync(
        GoalRepository(store, DateTime.now).activeGoal,
      ))!;
      expect(goal.source, GoalOrigin.general);
      expect(goal.catalogExamId, isNull);
    });
    testWidgets('edital em ${width}dp', (tester) async {
      await open(tester, width);
      await tap(tester, find.text('Continuar'));
      await tap(tester, find.text('Tenho o edital (PDF)'));
      await tap(tester, find.text('Escolher PDF'));
      expect(find.text('Passo 6 de 6 · Revisão'), findsOneWidget);
      await tap(tester, find.text('Analista').first);
      await tap(tester, find.text('Continuar'));
      await tap(tester, find.text('Continuar'));
      await finishOnboarding(tester);
      final goal = (await tester.runAsync(
        GoalRepository(store, DateTime.now).activeGoal,
      ))!;
      expect(goal.role, 'Analista');
      expect(goal.source, GoalOrigin.edital);
      expect(goal.essay, true);
      expect(goal.durationMinutes, 240);
      expect(goal.examDate, DateTime(2027, 9, 1));
      expect(goal.levels.length, 1);
    });
    testWidgets('primeiro acesso completo em ${width}dp', (tester) async {
      await open(tester, width);
      expect(find.text('Como podemos te chamar?'), findsOneWidget);
      expect(find.text('Etapa 1 de 5'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Ana');
      await tap(tester, find.text('Continuar'));

      expect(find.text('O que você vai estudar?'), findsOneWidget);
      await tap(tester, find.text('Um concurso da lista'));
      await tap(tester, find.text('Não achei o meu'));
      final next = find.widgetWithText(FilledButton, 'Continuar');
      expect(tester.widget<FilledButton>(next).onPressed, isNull);
      // "sim" não é nome de concurso: o erro aparece embaixo do campo.
      await tester.enterText(find.widgetWithText(TextField, 'Concurso'), 'sim');
      await tap(tester, next);
      expect(find.text('Isso não parece um nome válido.'), findsOneWidget);
      expect(find.text('Confirme seu objetivo'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Concurso'),
        'INSS',
      );
      await tap(tester, find.text('Cebraspe'));
      await tap(tester, find.text('Ainda sem edital'));
      await tap(tester, next);

      expect(find.text('Etapa 4 de 5'), findsOneWidget);
      await tap(tester, find.text('Informática'));
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Médio'))
            .selected,
        isTrue,
      );
      await tap(tester, find.text('Nunca estudei'));
      await tap(tester, find.text('Continuar'));
      expect(find.text('Etapa 5 de 5'), findsOneWidget);
      expect(find.text('Dias de descanso'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tap(tester, find.text('Sex'));
      await tap(tester, find.text('45 min'));
      await tap(tester, find.text('1 h').last);
      await finishOnboarding(tester);
      expect(tester.takeException(), isNull);

      expect(find.text('Bom dia, Ana'), findsOneWidget);
      expect(find.text('Abrir revisão'), findsNothing);
      expect(find.textContaining('primeira atividade de hoje'), findsOneWidget);
      final home = tester.element(find.text('Bom dia, Ana'));
      final planner = StudyScope.of(home).planner;
      expect(planner.latest!.routine.profile.dailyMinutes, [
        60,
        60,
        60,
        60,
        0,
        0,
        0,
      ]);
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

  testWidgets('Meu edital abre o leitor de PDF com objetivo salvo', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveSetting('onboarding', 'done');
      await GoalRepository(
        store,
        () => DateTime(2026, 12, 17),
      ).saveGoal(const Goal(exam: 'INSS'));
    });
    await open(tester, 390);
    await tap(tester, find.byTooltip('Abrir menu'));
    await tap(tester, find.text('Meu edital'));
    await tap(tester, find.text('Trocar ou enviar PDF'));
    expect(find.text('Escolher PDF'), findsOneWidget);
    expect(find.text('Confirme seu objetivo'), findsNothing);
    await tap(tester, find.text('Escolher PDF'));
    expect(find.text('Passo 6 de 6 · Revisão'), findsOneWidget);
  });

  testWidgets('barra do sistema acompanha o tema do app com celular claro', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.resetPadding);
    final overlay = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
        overlay.add(call);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await open(tester, 390);
    final screen = tester.element(find.byType(OnboardingScreen));
    final session = StudyScope.of(screen);
    for (final dark in [true, false]) {
      session.style(session.appearance.copyWith(dark: dark));
      await tester.pumpAndSettle();
      final brightness = dark ? Brightness.light : Brightness.dark;
      final color = Theme.of(screen).colorScheme.surfaceContainerLow;
      expect(
        overlay.last.arguments,
        containsPair(
          'systemNavigationBarIconBrightness',
          brightness.toString(),
        ),
      );
      expect(
        overlay.last.arguments,
        containsPair('systemNavigationBarColor', color.toARGB32()),
      );
      final paintedInset = find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == color,
      );
      expect(
        tester.getRect(paintedInset),
        const Rect.fromLTWH(0, 712, 390, 48),
      );
    }
  });

  testWidgets('quem já passou pelo primeiro acesso vai direto à Home', (
    tester,
  ) async {
    await tester.runAsync(() => store.saveSetting('onboarding', 'skipped'));
    await open(tester, 390);
    expect(find.text('Como podemos te chamar?'), findsNothing);
    expect(find.text('Bom dia!'), findsOneWidget);
  });
}
