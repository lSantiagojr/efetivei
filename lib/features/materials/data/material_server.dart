import 'package:supabase_flutter/supabase_flutter.dart';

import '../../account/domain/managed_account.dart';
import '../domain/material.dart';

class RpcMaterialServer implements MaterialServer {
  RpcMaterialServer(this.account);
  final ManagedAccount? account;

  String? get _user => account?.socialUserId;

  Future<Object?> _rpc(
    String name, [
    Map<String, dynamic> values = const {},
  ]) async {
    final current = _user;
    if (current == null) {
      throw const MaterialProblem(
        'Entre com o Google para ver os compartilhamentos.',
      );
    }
    try {
      final result = await account!
          .socialRpc(name, values)
          .timeout(const Duration(seconds: 10));
      if (_user != current) {
        throw const MaterialProblem('A conta mudou. Tente novamente.');
      }
      return result;
    } on PostgrestException catch (e) {
      throw MaterialProblem(switch (e.message) {
        'nao_amigo' || 'amigo_invalido' || 'amigo_nao_aceito' =>
          'O compartilhamento está disponível para amizades aceitas.',
        _ =>
          'O servidor recusou a operação. Confira sua conta e tente novamente.',
      });
    }
  }

  @override
  Future<List<SharedMaterial>> received() async {
    final rows = await _rpc('shared_with_me') as List;
    return [
      for (final row in rows)
        SharedMaterial(
          id: row['id'] as String,
          title: row['title'] as String,
          size: row['bytes'] as int,
          link: Uri.parse(row['link'] as String),
          owner: MaterialFriend(
            id: row['owner']['id'] as String,
            name: row['owner']['name'] as String? ?? 'Amigo',
            photo: row['owner']['photo'] as String?,
          ),
        ),
    ];
  }

  @override
  Future<Map<String, SentMaterial>> sent() async {
    final rows = await _rpc('my_shared_materials') as List;
    return {
      for (final row in rows)
        row['id'] as String: (
          driveId: row['drive_file_id'] as String,
          friends: (row['friends'] as List).cast<String>().toSet(),
        ),
    };
  }

  @override
  Future<void> share(StudyMaterial item, Set<String> friends) async {
    final result = await _rpc('share_material', {
      'id': item.id,
      'title': item.title,
      'drive_file_id': item.driveId,
      'bytes': item.size,
      'friends': friends.toList(),
    });
    if (result is! Map || result['id'] != item.id) {
      throw const MaterialProblem(
        'O servidor não confirmou o compartilhamento.',
      );
    }
  }

  Future<void> _confirm(String name, Map<String, dynamic> values) async {
    final result = await _rpc(name, values);
    if (result is! Map || result['ok'] != true) {
      throw const MaterialProblem('O servidor não confirmou a remoção.');
    }
  }

  @override
  Future<void> unshare(String id, String friend) =>
      _confirm('unshare_material', {'id': id, 'friend': friend});

  @override
  Future<void> remove(String id) => _confirm('delete_material', {'id': id});
}
