import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/social.dart';

// `providers` lista todos os vínculos; `provider` traz só o primeiro.
bool _google(Map<String, dynamic> metadata) =>
    metadata['provider'] == 'google' ||
    (metadata['providers'] as List? ?? const []).contains('google');

class CloudSocial implements SocialServer {
  SupabaseClient get client => Supabase.instance.client;
  @override
  String? get user {
    final u = client.auth.currentUser;
    if (u == null || u.isAnonymous || !_google(u.appMetadata)) {
      return null;
    }
    return u.id;
  }

  @override
  Stream<String?> get changes =>
      client.auth.onAuthStateChange.map((_) => user).distinct();
  @override
  Future<Object?> request(String rpc, Json args) async {
    try {
      return await client.rpc<Object?>(rpc, params: args);
    } on PostgrestException catch (e) {
      if (e.message.contains('Exception') || e.code == '503') {
        throw const SocialError(Social.offline);
      }
      throw rpcError(e.message, rejected: e.code == 'P0001');
    }
  }

  @override
  Stream<int> watch(String room) => const Stream<int>.empty();
}
