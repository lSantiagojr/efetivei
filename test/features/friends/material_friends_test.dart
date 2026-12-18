import 'package:efetivei/features/friends/data/material_friends.dart';
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:flutter_test/flutter_test.dart';

class _Server implements SocialServer {
  _Server(this.user);
  @override
  final String? user;
  @override
  Stream<String?> get changes => const Stream.empty();
  @override
  Stream<int> watch(String room) => const Stream.empty();
  @override
  Future<Object?> request(String rpc, Json args) async => [
    {'id': 'a', 'name': 'Ana', 'photo': null, 'status': 'accepted'},
    {'id': 'b', 'name': 'Bia', 'photo': null, 'status': 'pending'},
  ];
}

void main() {
  test('materiais só oferecem amigos aceitos', () async {
    final friends = await AcceptedFriends(_Server('eu')).accepted();
    expect(friends.map((f) => f.id), ['a']);
  });

  test('sem conta, a lista de amigos falha em vez de vir vazia', () {
    expect(
      AcceptedFriends(_Server(null)).accepted(),
      throwsA(isA<SocialError>()),
    );
  });
}
