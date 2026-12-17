import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/materials/data/material_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('v5 preserva preferências e catálogo, grava material e reabre na versão atual', () async {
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
      expect(row.read<int>('user_version'), 7);
      expect(await next.readSetting('study'), 'progresso');
      expect((await next.select(next.subjects).get()).length, before);
      final store = DriftMaterialStore(next);
      id = await store.add('Anotações', Uint8List.fromList([1, 2, 3]));
      await store.pending(id, 'google-sub', 'pending_drive_id');
      final material = await next.select(next.studyMaterials).getSingle();
      expect(material.ownerGoogleSub, 'google-sub');
    } finally {
      await next.close();
    }

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    expect(await reopened.readSetting('study'), 'progresso');
    final store = DriftMaterialStore(reopened);
    final material = (await store.watch().first).single;
    expect(material.id, id);
    expect(material.owner, 'google-sub');
    expect(await store.pdf(id), [1, 2, 3]);
  });

  test('v6 troca a coluna de posse e conserva o PDF local', () async {
    Directory('build').createSync(recursive: true);
    final dir = Directory('build').createTempSync('test-materials-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('efetivei.sqlite'));
    final old = AppDatabase(NativeDatabase(file));
    final String id;
    try {
      id = await DriftMaterialStore(old)
          .add('Resumo', Uint8List.fromList([4, 5]));
      await old.customStatement(
        'ALTER TABLE study_materials RENAME COLUMN owner_google_sub TO owner_id',
      );
      await old.customStatement('PRAGMA user_version = 6');
    } finally {
      await old.close();
    }
    final next = AppDatabase(NativeDatabase(file));
    addTearDown(next.close);
    final store = DriftMaterialStore(next);
    expect((await store.watch().first).single.id, id);
    expect(await store.pdf(id), [4, 5]);
  });
}
