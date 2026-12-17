import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/friends/ui/friends_screen.dart';

import 'social_check.dart' as friends;

class _Inbox extends friends.FriendServer {
  String? requested;
  @override
  Future<Object?> request(String rpc, Json args) async {
    if (rpc == 'request_friend') {
      requested = args['code'];
      return {'ok': true};
    }
    if (rpc == 'list_friends') return <Json>[];
    return super.request(rpc, args);
  }
}

void main() {
  testWidgets('Pedido enviado é confirmado sem uma lista de enviados', (
    tester,
  ) async {
    final server = _Inbox();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: FriendsScreen(Social(server, 'a'))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'abcd2345');
    await tester.ensureVisible(find.text('Enviar pedido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar pedido'));
    await tester.pumpAndSettle();
    expect(server.requested, 'ABCD2345');
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Pedido enviado'),
      ),
      findsOneWidget,
    );
    expect(find.text('Cancelar pedido'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });
  test('Amizades, limite de pedidos e troca de conta', friends.main);
}
