import 'package:efetivei/app/widgets/confetti.dart';
import 'package:efetivei/app/widgets/count_up.dart';
import 'package:efetivei/app/widgets/press_feedback.dart';
import 'package:efetivei/app/widgets/rise_in.dart';

import 'dart:convert';

import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/rooms/ui/create_screen.dart';
import 'package:efetivei/features/rooms/domain/room_bank.dart';
import 'package:efetivei/app/widgets/option_tile.dart';
import 'package:efetivei/features/questions/ui/question_map.dart';

import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/friends/ui/friends_screen.dart';
import 'package:efetivei/features/rooms/domain/round_controller.dart';
import 'package:efetivei/features/rooms/domain/social_connection.dart';
import 'package:efetivei/features/rooms/ui/round_screen.dart';
import 'package:efetivei/features/rooms/ui/rooms_screen.dart';
import 'package:efetivei/features/rooms/ui/room_invite_art.dart';
import 'package:efetivei/features/rooms/ui/result_screen.dart';
import 'package:efetivei/features/rooms/ui/podium.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'contract_check.dart' show fixture;
import 'fake_room.dart';

class _CreateClient extends FakeClient {
  _CreateClient(super.room, super.user);
  Json? creation;
  @override
  Future<Object?> request(String rpc, Json args) async {
    if (rpc == 'list_friends') return [];
    if (rpc == 'create_room') {
      creation = args;
      return {'id': 'new'};
    }
    return super.request(rpc, args);
  }
}

Session sessionFor(FakeRoom room) {
  final registry = ActionRegistry();
  registry.register(
    AppAction<String, bool>(
      name: 'study.select',
      validate: (_) => [],
      execute: (_) async => const ActionSuccess(true),
    ),
  );
  registry.register(
    AppAction<bool, PracticeSnapshot>(
      name: 'practice.open',
      validate: (_) => [],
      execute: (_) async => ActionSuccess(
        PracticeSnapshot([
          for (var i = 0; i < 8; i++)
            PracticeQuestion(
              id: 'q$i',
              createdAt: room.now,
              updatedAt: room.now,
              subjectKey: i < 3 ? 'pt' : 'mat',
              subjectLabel: i < 3 ? 'Português' : 'Matemática',
              topic: i < 3
                  ? 'Crase'
                  : i < 6
                  ? 'Frações'
                  : 'Soma',
              bookmarked: false,
              payload: jsonEncode({
                'prompt': 'Teste $i',
                'options': {'A': 'Sim', 'B': 'Não'},
                'answer': 'B',
              }),
            ),
        ], const []),
      ),
    ),
  );
  final session = Session(registry, () => room.now, Random(3), () {});
  addTearDown(session.dispose);
  addTearDown(room.events.close);
  return session;
}

void main() {
  for (final brightness in Brightness.values) {
    for (final reduced in [false, true]) {
      testWidgets(
        'convite sem login em ${brightness.name}, movimento reduzido=$reduced',
        (tester) async {
          tester.view.physicalSize = const Size(320, 650);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: reduced,
                  textScaler: const TextScaler.linear(2),
                ),
                child: child!,
              ),
              home: Scaffold(body: studyView(StudyTab.salas)),
            ),
          );
          final illustration = find.byType(RoomInviteArt);
          expect(illustration, findsOneWidget);
          final animation = find.ancestor(
            of: illustration,
            matching: find.byWidgetPredicate(
              (widget) => widget is TweenAnimationBuilder<double>,
            ),
          );
          expect(animation, reduced ? findsNothing : findsOneWidget);
          await tester.pumpAndSettle();
          final login = find.widgetWithText(FilledButton, 'Entrar com Google');
          await tester.scrollUntilVisible(login, 120);
          await tester.pumpAndSettle();
          expect(login.hitTestable(), findsOneWidget);
          expect(tester.widget<FilledButton>(login).onPressed, isNotNull);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('movimento reduzido, ação imediata e descarte durante confete', (
    tester,
  ) async {
    var taps = 0;
    Widget screen(bool reduced) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(
          body: Stack(
            children: [
              Center(
                child: PressFeedback(
                  onPressed: () => taps++,
                  builder: (press) => FilledButton(
                    onPressed: press,
                    child: const RiseIn(
                      order: 2,
                      child: CountUp(19, suffix: ' acertos'),
                    ),
                  ),
                ),
              ),
              const Positioned.fill(child: Confetti()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(screen(true));
    expect(find.text('19 acertos'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Confetti),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    await tester.tap(find.text('19 acertos'));
    expect(taps, 1);
    await tester.pumpWidget(screen(false));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.descendant(
        of: find.byType(Confetti),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byType(FilledButton));
    expect(taps, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('criar com dois assuntos e ajustar ao total disponível', (
    tester,
  ) async {
    final room = FakeRoom('exam', 'anonymous');
    final session = sessionFor(room);
    final client = _CreateClient(room, 'a');
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: CreateScreen(
          Social(client, 'a'),
          session,
          seed: const {
            'name': 'Revisão de sábado',
            'selection': {
              'pt': ['Crase'],
              'mat': ['Frações'],
            },
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Há 6 questões'), findsOneWidget);
    await tester.tap(find.text('Escolher matérias e assuntos'));
    await tester.pumpAndSettle();
    expect(find.text('Outras matérias'), findsOneWidget);
    expect(find.text('Matemática'), findsNothing);
    await tester.enterText(find.byType(TextField), 'fracoes');
    await tester.pumpAndSettle();
    expect(find.text('Frações'), findsOneWidget);
    await tester.tap(find.text('Usar seleção'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar 6 questões'));
    await tester.pumpAndSettle();
    expect(find.textContaining('3 de Português'), findsWidgets);
    expect(find.textContaining('3 de Matemática'), findsWidgets);
    await tester.tap(find.text('Criar sala').last);
    await tester.pumpAndSettle();
    expect(client.creation?['pace'], 'exam');
    expect(client.creation?['exam_minutes'], 30);
    expect(client.creation?['seconds_per_question'], isNull);
    expect(client.creation?['name'], 'Revisão de sábado');
    final summary = client.creation?['summary'] as Json;
    expect(summary['question_count'], 6);
    expect(summary['minutes'], 30);
    expect(summary['seconds'], isNull);
    expect(
      summary['content'],
      unorderedEquals([
        ['Português', 'Crase'],
        ['Matemática', 'Frações'],
      ]),
    );
    final batch = await RoomBank(session, 'a', 'new').batch(6);
    expect(batch.length, 6);
    expect(batch.map((q) => q['topic']).toSet(), {'Crase', 'Frações'});
    expect(tester.takeException(), isNull);
  });

  for (final hasSummary in [true, false]) {
    testWidgets('lista e espera de sala com resumo $hasSummary', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final room = FakeRoom('exam', 'open');
      if (hasSummary) {
        room.summary = {
          'question_count': 5,
          'minutes': 20,
          'seconds': null,
          'content': [
            ['Português', 'Crase'],
            ['Matemática', 'Frações'],
          ],
        };
      }
      final session = sessionFor(room);
      final connection = SocialConnection();
      addTearDown(connection.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RoomsScreen(
              Social(FakeClient(room, 'b'), 'b'),
              session,
              connection,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final summary = find.text(
        '5 questões · 20 min para a prova toda\nPortuguês · Crase\nMatemática · Frações',
      );
      expect(find.text('Estudo'), findsOneWidget);
      expect(summary, hasSummary ? findsOneWidget : findsNothing);
      await tester.ensureVisible(find.text('Abrir sala'));
      await tester.tap(find.text('Abrir sala'));
      await tester.pumpAndSettle();
      expect(find.text('ABC234'), findsOneWidget);
      expect(find.text('Aguardando o anfitrião'), findsOneWidget);
      expect(summary, hasSummary ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('troca resposta no modo anfitrião até o fechamento', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final room = FakeRoom('host', 'open')..start();
    final session = sessionFor(room);
    await tester.pumpWidget(
      MaterialApp(
        home: RoundScreen(Social(FakeClient(room, 'b'), 'b'), session, 'room'),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.byType(OptionTile).first);
    await tap(find.text('Enviar resposta'));
    expect(room.answers['b']?['choice'], 0);
    await tap(find.byType(Checkbox));
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await tap(find.text('Chutei'));
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    await tap(find.byType(OptionTile).at(1));
    await tap(find.text('Atualizar resposta'));
    expect(room.answers['b']?['choice'], 1);
    expect(find.text('Resposta trocada'), findsOneWidget);

    await Social(
      FakeClient(room, 'a'),
      'a',
    ).send('advance_room', {'room': 'room', 'expected_version': room.version});
    await tester.pumpAndSettle();
    expect(find.text('Gabarito · A'), findsOneWidget);
    expect(find.text('Atualizar resposta'), findsNothing);
    expect(
      tester
          .widgetList<OptionTile>(find.byType(OptionTile))
          .map((w) => w.onTap),
      everyElement(isNull),
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('mapa, revisão, troca imediata, abertas e entrega sem notas', (
    tester,
  ) async {
    final room = FakeRoom('exam', 'anonymous')..start();
    final session = sessionFor(room);
    await tester.pumpWidget(
      MaterialApp(
        home: RoundScreen(Social(FakeClient(room, 'b'), 'b'), session, 'room'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump();
    }

    await tap(find.text('Pular'));
    await tap(find.byTooltip('Marcar para revisar'));
    await tap(find.byTooltip('Mapa de questões'));
    final map = tester.widget<QuestionMap>(find.byType(QuestionMap));
    expect(map.states.take(2), [
      QuestionMapState.skipped,
      QuestionMapState.review,
    ]);
    await tap(find.text('1'));
    await tap(find.byType(OptionTile).first);
    expect(room.answers['b']?['choice'], 0);
    await tap(find.byType(OptionTile).at(1));
    expect(room.answers['b']?['choice'], 1);
    await tap(find.byTooltip('Entregar prova'));
    expect(find.textContaining('4 em aberto'), findsOneWidget);
    await tap(find.text('Ir à primeira em aberto'));
    expect(find.text('Questão 2 de 5'), findsOneWidget);
    await tap(find.byTooltip('Entregar prova'));
    await tap(find.text('Entregar'));
    expect(room.submitted, contains('b'));
    expect(find.textContaining('Prova entregue'), findsOneWidget);
    expect(find.textContaining('acertos'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sala anônima mostra a contagem de respostas a um convidado', (
    tester,
  ) async {
    final room = FakeRoom('host', 'anonymous')..start();
    room.answers['a'] = {'position': 1, 'choice': 0};
    final session = sessionFor(room);
    await tester.pumpWidget(
      MaterialApp(
        home: RoundScreen(Social(FakeClient(room, 'b'), 'b'), session, 'room'),
      ),
    );
    await tester.pumpAndSettle();
    final count = find.text('1 de 3 já responderam');
    await tester.scrollUntilVisible(count, 180);
    expect(count, findsOneWidget);
    expect(find.textContaining('a · anfitrião'), findsNothing);
    expect(find.textContaining('aguardando resposta'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('avisa quando a conexão cai com a confirmação aberta', (
    tester,
  ) async {
    final room = FakeRoom('exam', 'anonymous')..start();
    final session = sessionFor(room);
    final client = FakeClient(room, 'b');
    await tester.pumpWidget(
      MaterialApp(home: RoundScreen(Social(client, 'b'), session, 'room')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Entregar prova'));
    await tester.pumpAndSettle();
    client.connected = false;
    room.events.add(1);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Entregar'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Sem rede. Reconecte para entregar a prova.'),
      findsOneWidget,
    );
    expect(room.submitted, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('resultado solo zerado oferece revisão sem comemorar', (
    tester,
  ) async {
    final room = FakeRoom('host', 'anonymous');
    final session = sessionFor(room);
    final api = Social(FakeClient(room, 'a'), 'a');
    final person = {'id': 'a', 'name': 'Ana', 'rank': 1, 'correct': 0};
    final round = RoundController(api, MemoryBank(), session.now)
      ..result = {
        'me': person,
        'ranking': [person],
      };
    addTearDown(round.dispose);
    await tester.pumpWidget(MaterialApp(home: ResultScreen(round)));
    await tester.pumpAndSettle();
    expect(
      find.text('Ana, desta vez foram 0 acertos. Vamos rever as questões?'),
      findsOneWidget,
    );
    expect(find.byType(Podium), findsNothing);
    expect(find.byType(Confetti), findsNothing);
    expect(find.byIcon(Icons.workspace_premium), findsNothing);
    expect(find.text('Rever questões').hitTestable(), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('320 dp a 200% · correção e resultado · escuro $dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final room = FakeRoom('host', 'open')
        ..start()
        ..advance();
      final session = Session(
        ActionRegistry(),
        () => room.now,
        Random(2),
        () {},
      );
      final api = Social(FakeClient(room, 'b'), 'b');
      addTearDown(session.dispose);
      addTearDown(room.events.close);
      Future<void> show(Widget screen) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 680),
                textScaler: TextScaler.linear(2),
              ),
              child: screen,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(RoundScreen(api, session, 'room'));
      await tester.scrollUntilVisible(find.text('Gabarito · A'), 240);
      expect(find.text('a · não marcou'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Aguardando o anfitrião'), 240);
      expect(tester.takeException(), isNull);
      final round = RoundController(api, MemoryBank(), () => room.now)
        ..state = room.state('b')
        ..result = fixture('room_results', 'open_exam')['response'];
      await show(ResultScreen(round));
      await tester.scrollUntilVisible(find.text('Para revisar'), 250);
      expect(tester.takeException(), isNull);
      await show(const ProviderScope(child: FriendsScreen(null)));
      expect(find.textContaining('Entre com o Google'), findsOneWidget);
      round.dispose();
    });
  }
}
