import '../../materials/domain/material.dart';
import '../domain/social.dart';

/// Amigos aceitos, para escolher com quem compartilhar um material.
class AcceptedFriends implements MaterialFriends {
  const AcceptedFriends(this.server);
  final SocialServer server;

  @override
  Future<List<MaterialFriend>> accepted() async {
    final user = server.user;
    if (user == null) throw const SocialError('Entre com sua conta Google.');
    return [
      for (final f in await Social(server, user).friends())
        if (f['status'] == 'accepted')
          MaterialFriend(
            id: f['id'] as String,
            name: f['name'] as String? ?? 'Amigo',
            photo: f['photo'] as String?,
          ),
    ];
  }
}
