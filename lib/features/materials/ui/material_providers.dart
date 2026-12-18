import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/material.dart';
import '../domain/material_actions.dart';

final materialActionsProvider = Provider<MaterialActions?>((ref) => null);
final materialFriendsProvider = Provider<MaterialFriends?>((ref) => null);
final materialSessionProvider = StreamProvider<String?>(
  (ref) => const Stream.empty(),
);
