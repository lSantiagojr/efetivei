import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'db/database.dart';
part 'providers.g.dart';

@Riverpod(keepAlive: true)
AppDatabase storage(Ref ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
}
