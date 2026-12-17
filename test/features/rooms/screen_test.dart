import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/friends/ui/friends_screen.dart';
import 'package:efetivei/features/rooms/domain/round_controller.dart';
import 'package:efetivei/features/rooms/ui/round_screen.dart';
import 'package:efetivei/features/rooms/ui/result_screen.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'contract_check.dart' show fixture;
import 'fake_room.dart';

void main() {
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
