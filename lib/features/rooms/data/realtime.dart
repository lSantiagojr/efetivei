import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../friends/data/cloud_social.dart';

class RoomCloud extends CloudSocial {
  @override
  Stream<int> watch(String room) {
    final channel = client.channel(
      'room:$room',
      opts: const RealtimeChannelConfig(private: true),
    );
    final updates = StreamController<int>(
      onCancel: () async {
        await client.removeChannel(channel);
      },
    );
    channel
        .onBroadcast(
          event: 'room_changed',
          callback: (message) {
            final payload = message['payload'] ?? message;
            if (payload['version'] case final int version) updates.add(version);
          },
        )
        .subscribe();
    return updates.stream;
  }
}
