import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/materials/data/material_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'v5 preserva preferências e catálogo, grava material e reabre na v6',
    () async {
      Directory('build').createSync(recursive: true);
      final dir = Directory('build').createTempSync('test-materials-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File.fromUri(dir.uri.resolve('efetivei.sqlite'));
      final old = AppDatabase(NativeDatabase(file));
      final int before;
      try {
        await old.saveSetting('study', 'progresso');
        before = (await old.select(old.subjects).get()).length;
        await old.customStatement('DROP TABLE study_materials');
        await old.customStatement('PRAGMA user_version = 5');
      } finally {
        await old.close();
      }

      final next = AppDatabase(NativeDatabase(file));
      final String id;
      try {
        final row = await next.customSelect('PRAGMA user_version').getSingle();
        expect(row.read<int>('user_version'), 6);
        expect(await next.readSetting('study'), 'progresso');
        expect((await next.select(next.subjects).get()).length, before);
        id = await DriftMaterialStore(next)
            .add('Anotações', Uint8List.fromList([1, 2, 3]));
      } finally {
        await next.close();
      }

      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      expect(await reopened.readSetting('study'), 'progresso');
      expect((await DriftMaterialStore(reopened).watch().first).single.id, id);
      expect(await DriftMaterialStore(reopened).pdf(id), [1, 2, 3]);
    },
  );
}
