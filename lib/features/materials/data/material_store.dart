import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../domain/material.dart';

class DriftMaterialStore implements MaterialStore {
  DriftMaterialStore(this._db);
  final AppDatabase _db;

  StudyMaterial _item(MaterialRow row) => StudyMaterial(
    id: row.id,
    title: row.title,
    size: row.size,
    driveId: row.driveId,
    owner: row.ownerGoogleSub,
    pendingId: row.pendingDriveId,
    linkManaged: row.linkManaged,
  );

  @override
  Stream<List<StudyMaterial>> watch() {
    final t = _db.studyMaterials;
    final query = _db.selectOnly(t)
      ..addColumns([
        t.id,
        t.title,
        t.size,
        t.driveId,
        t.ownerGoogleSub,
        t.pendingDriveId,
        t.linkManaged,
      ])
      ..orderBy([OrderingTerm.desc(t.createdAt)]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          StudyMaterial(
            id: row.read(t.id)!,
            title: row.read(t.title)!,
            size: row.read(t.size)!,
            driveId: row.read(t.driveId),
            owner: row.read(t.ownerGoogleSub),
            pendingId: row.read(t.pendingDriveId),
            linkManaged: row.read(t.linkManaged)!,
          ),
      ],
    );
  }

  @override
  Future<StudyMaterial> get(String id) async {
    final row = await (_db.select(
      _db.studyMaterials,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) throw const MaterialProblem('Este material foi removido.');
    return _item(row);
  }

  @override
  Future<Uint8List?> pdf(String id) async {
    final t = _db.studyMaterials;
    final row =
        await (_db.selectOnly(t)
              ..addColumns([t.pdf])
              ..where(t.id.equals(id)))
            .getSingleOrNull();
    return row?.read(t.pdf);
  }

  @override
  Future<String> add(String title, Uint8List bytes) async {
    final row = await _db
        .into(_db.studyMaterials)
        .insertReturning(
          StudyMaterialsCompanion.insert(
            title: title,
            size: bytes.length,
            pdf: Value(bytes),
          ),
        );
    return row.id;
  }

  Future<void> _write(String id, StudyMaterialsCompanion change) async {
    await (_db.update(_db.studyMaterials)..where((t) => t.id.equals(id))).write(
      change.copyWith(updatedAt: Value(DateTime.timestamp())),
    );
  }

  @override
  Future<void> pending(String id, String owner, String? fileId) => _write(
    id,
    StudyMaterialsCompanion(
      ownerGoogleSub: Value(owner),
      pendingDriveId: Value(fileId),
    ),
  );

  @override
  Future<void> moved(String id, String fileId) => _write(
    id,
    StudyMaterialsCompanion(
      driveId: Value(fileId),
      pendingDriveId: const Value(null),
      pdf: const Value(null),
    ),
  );

  @override
  Future<void> rename(String id, String title) =>
      _write(id, StudyMaterialsCompanion(title: Value(title)));

  @override
  Future<void> manageLink(String id, bool managed) =>
      _write(id, StudyMaterialsCompanion(linkManaged: Value(managed)));

  @override
  Future<void> remove(String id) async {
    await (_db.delete(_db.studyMaterials)..where((t) => t.id.equals(id))).go();
  }
}
