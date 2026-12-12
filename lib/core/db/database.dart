import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:uuid/uuid.dart';

part 'database.g.dart';

mixin SyncColumns on Table {
  TextColumn get id => text().clientDefault(const Uuid().v4)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class Preferences extends Table with SyncColumns {
  TextColumn get name => text().unique()();
  TextColumn get value => text()();
}

@DriftDatabase(tables: [Preferences])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'efetivei',
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
              ),
            ),
      );
  @override
  int get schemaVersion => 1;

  Future<String?> readTheme() => readSetting('theme');
  Future<String?> readSetting(String key) async =>
      (await (select(preferences)
                ..where((t) => t.name.equals(key) & t.deletedAt.isNull()))
              .getSingleOrNull())
          ?.value;

  Future<void> saveTheme(String mode) => saveSetting('theme', mode);
  Future<void> saveSetting(String key, String mode) async {
    await into(preferences).insert(
      PreferencesCompanion.insert(name: key, value: mode),
      onConflict: DoUpdate(
        (_) => PreferencesCompanion(
          value: Value(mode),
          updatedAt: Value(DateTime.timestamp()),
          deletedAt: const Value(null),
        ),
        target: [preferences.name],
      ),
    );
  }
}
