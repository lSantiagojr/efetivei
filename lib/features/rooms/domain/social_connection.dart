import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../friends/domain/social.dart';

class SocialConnection extends ValueNotifier<Social?> {
  SocialConnection() : super(null);
  StreamSubscription<String?>? _changes;
  String? resume;
  void connect(SocialServer server, void Function(String?) announce) {
    void bind(String? user) async {
      if (user == value?.user) return;
      resume = null;
      value = user == null ? null : Social(server, user);
      final api = value;
      if (api == null) return;
      try {
        final rooms = await api.rooms();
        if (value != api) return;
        final current = rooms
            .where(
              (r) =>
                  r['invited_by'] == null &&
                  const ['question', 'exam', 'reveal'].contains(r['phase']),
            )
            .firstOrNull;
        if (current != null) {
          resume = current['id'];
          announce(null);
          return;
        }
        final pending = (await api.friends()).where(
          (p) => p['status'] == 'pending' && p['direction'] == 'incoming',
        );
        if (value == api &&
            (pending.isNotEmpty || rooms.any((r) => r['invited_by'] != null))) {
          announce('Você tem convites ou pedidos. Confira em Salas.');
        }
      } on SocialError catch (_) {
        /* A aba tenta novamente ao abrir. */
      }
    }

    bind(server.user);
    _changes = server.changes.listen(bind);
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }
}
