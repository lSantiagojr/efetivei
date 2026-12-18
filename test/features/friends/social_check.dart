import 'package:efetivei/features/friends/domain/social.dart';

import '../rooms/contract_check.dart' show check, fixture;

class FriendServer implements SocialServer {
  @override
  String? user = 'a';
  @override
  Stream<String?> get changes => const Stream.empty();
  @override
  Stream<int> watch(String room) => const Stream.empty();
  bool limited = false;
  final calls = <String>[];
  @override
  Future<Object?> request(String rpc, Json args) async {
    calls.add(rpc);
    final data = fixture(rpc, limited ? 'rate_limit' : null);
    check(args.toString() == data['request'].toString(), rpc);
    return data['response'];
  }
}

Future<void> main() async {
  final server = FriendServer();
  final social = Social(server, 'a');
  check((await social.send('my_friend_code'))['code'].length == 8, 'Código');
  check((await social.friends()).single['status'] == 'accepted', 'Lista');
  for (final rpc in ['request_friend', 'answer_friend', 'remove_friend']) {
    check(
      (await social.send(rpc, fixture(rpc)['request']))['ok'],
      'Resposta $rpc',
    );
  }
  server.limited = true;
  try {
    await social.send('request_friend', fixture('request_friend')['request']);
    throw StateError('Limite ignorado');
  } on SocialError catch (e) {
    check(e.message.contains('Limite'), 'Limite de pedidos');
  }
  server.user = 'b';
  try {
    await social.friends();
    throw StateError('Conta antiga');
  } on SocialError catch (_) {
    check(server.calls.length == 6, 'Bloqueio antes da consulta');
  }
}
