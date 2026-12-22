import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:efetivei/app/layout/breakpoints.dart';
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/friends/ui/friends_screen.dart';
import 'package:efetivei/features/questions/ui/question_map.dart';
import 'package:efetivei/features/rooms/domain/round_controller.dart';
import 'package:efetivei/features/rooms/domain/social_connection.dart';
import 'package:efetivei/features/rooms/ui/create_screen.dart';
import 'package:efetivei/features/rooms/ui/result_screen.dart';
import 'package:efetivei/features/rooms/ui/podium.dart';
import 'package:efetivei/features/rooms/ui/rooms_screen.dart';
import 'package:efetivei/features/rooms/ui/round_screen.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'contract_check.dart' show fixture;
import 'fake_room.dart';
import 'screen_test.dart' show sessionFor;

class _SocialClient extends FakeClient {
  _SocialClient(super.room, super.user);

  @override
  Future<Object?> request(String rpc, Json args) async => switch (rpc) {
    'my_friend_code' => {'code': 'ABC234XY'},
    'list_friends' => [
      {
        'id': 'c',
        'name': 'Carla',
        'status': 'pending',
        'direction': 'incoming',
      },
    ],
    _ => super.request(rpc, args),
  };
}

class _EmptySocialClient extends _SocialClient {
  _EmptySocialClient(super.room, super.user);

  @override
  Future<Object?> request(String rpc, Json args) async => switch (rpc) {
    'my_rooms' || 'list_friends' => [],
    _ => super.request(rpc, args),
  };
}

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Salas e amigos em $width dp', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final desktop = width >= 960;
      final room = FakeRoom('exam', 'open');
      final session = sessionFor(room);
      final api = Social(_SocialClient(room, 'b'), 'b');
      final connection = SocialConnection();
      addTearDown(connection.dispose);

      Future<void> show(
        Widget screen,
        String title, {
        bool page = true,
        bool shell = false,
      }) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Builder(
                builder: (context) => Padding(
                  padding: EdgeInsets.only(
                    left: desktop && shell ? desktopMenuWidth(context) : 0,
                  ),
                  child: screen,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsWidgets);
        expect(
          find.byType(DesktopPage),
          desktop && page ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      }

      await show(
        Scaffold(body: studyView(StudyTab.salas)),
        'Salas',
        page: false,
        shell: true,
      );
      expect(
        find.byKey(const ValueKey('rooms-guest-desktop')),
        desktop ? findsOneWidget : findsNothing,
      );
      expect(find.byType(Podium), desktop ? findsOneWidget : findsNothing);
      expect(
        find.text('Treinar sem conta'),
        desktop ? findsOneWidget : findsNothing,
      );
      if (desktop) {
        await tester.ensureVisible(find.text('B · à'));
        await tester.tap(find.text('B · à'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Isso!'), findsOneWidget);
      }
      await show(
        Scaffold(body: RoomsScreen(api, session, connection)),
        'Salas',
        shell: true,
      );
      expect(find.text('Amigos · 1 pedido'), findsOneWidget);
      final emptyApi = Social(_EmptySocialClient(room, 'b'), 'b');
      await tester.pumpWidget(const SizedBox());
      await show(
        Scaffold(body: RoomsScreen(emptyApi, session, connection)),
        'Salas',
        shell: true,
      );
      expect(
        find.text('Sua primeira sala'),
        desktop ? findsOneWidget : findsNothing,
      );
      expect(find.text('Amigos'), findsOneWidget);
      await show(FriendsScreen(emptyApi), 'Amigos', shell: true);
      expect(find.text('Nenhum pedido recebido.'), findsOneWidget);
      await show(FriendsScreen(null), 'Amigos', shell: true);
      expect(find.text('Estude em grupo'), findsOneWidget);
      await show(CreateScreen(api, session), 'Criar sala', shell: true);
      await show(FriendsScreen(api), 'Amigos', shell: true);
      expect(find.text('Meu código'), findsOneWidget);
      await show(RoundScreen(api, session, 'room'), 'Estudo');
      await tester.pumpWidget(const SizedBox());
      room.start();
      await show(
        RoundScreen(api, session, 'room'),
        desktop ? 'Estudo' : '20:00',
      );
      expect(find.byType(QuestionMap), desktop ? findsOneWidget : findsNothing);
      if (desktop) {
        await tester.tap(
          find.descendant(
            of: find.byType(QuestionMap),
            matching: find.text('2'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Questão 2 de 5'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      final round = RoundController(api, MemoryBank(), () => room.now)
        ..state = room.state('b')
        ..result = fixture('room_results', 'open_exam')['response'];
      addTearDown(round.dispose);
      await show(
        ResultScreen(round),
        desktop ? 'Resultado da sala' : 'Resultado',
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final width in [1024.0, 1366.0, 1920.0]) {
    testWidgets('Primeiro uso compacto de salas em $width dp', (tester) async {
      tester.view.physicalSize = Size(width, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Padding(
                padding: EdgeInsets.only(left: desktopMenuWidth(context)),
                child: studyView(StudyTab.salas),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sala de exemplo'), findsOneWidget);
      expect(find.text('Pódio de exemplo · 10 questões'), findsOneWidget);
      expect(find.text('Treinar sem conta'), findsOneWidget);
      expect(find.text('Experimente uma questão da sala'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final reduced in [false, true]) {
    testWidgets('Pódio de três pessoas, movimento reduzido=$reduced', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final room = FakeRoom('host', 'anonymous');
      final api = Social(_SocialClient(room, 'b'), 'b');
      addTearDown(room.events.close);
      final response = fixture('room_results')['response'] as Json;
      final people = <Json>[
        for (final (i, name) in [
          'Ana Maria',
          'Bruno Silva',
          'Carla Dias',
        ].indexed)
          {
            'id': '$i',
            'name': name,
            'rank': i + 1,
            'correct': 3 - i,
            'answered': 3,
          },
      ];
      final round = RoundController(api, MemoryBank(), () => room.now)
        ..state = room.state('b')
        ..result = {
          ...response,
          'me': <String, dynamic>{...response['me'] as Json, ...people.first},
          'ranking': people,
        };
      addTearDown(round.dispose);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: child!,
          ),
          home: ResultScreen(round),
        ),
      );
      await tester.pumpAndSettle();
      final podium = find.byType(Podium);
      expect(podium, findsOneWidget);
      expect(find.text('Ana Maria venceu esta rodada'), findsOneWidget);
      expect(
        find.descendant(of: podium, matching: find.text('2º')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: podium, matching: find.text('3º')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
