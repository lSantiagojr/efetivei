import 'dart:io';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/actions/preferences.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'reabrir banco preserva estudo e identificador da preferência',
    () async {
      final dir = await Directory.systemTemp.createTemp('efetivei-db-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File.fromUri(dir.uri.resolve('test.sqlite'));
      final db = AppDatabase(NativeDatabase(file));
      const study = '{"step":2}';
      late String id;
      try {
        expect(
          await preferencesRegistry(db).run('study.select', study),
          isA<ActionSuccess>(),
        );
        id = (await db.select(db.preferences).getSingle()).id;
      } finally {
        await db.close();
      }
      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      expect(await reopened.readSetting('study'), study);
      expect((await reopened.select(reopened.preferences).getSingle()).id, id);
    },
  );
}
