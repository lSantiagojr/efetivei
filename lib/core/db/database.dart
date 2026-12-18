import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../features/goal/data/catalog_seed.dart';

part 'database.g.dart';

const bookmarkEditPrefix = 'sync.bookmark.';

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

/// Matéria do catálogo. `custom` marca as criadas pelo usuário.
@DataClassName('SubjectRow')
class Subjects extends Table with SyncColumns {
  TextColumn get name => text()();
  BoolColumn get custom => boolean().withDefault(const Constant(false))();
  IntColumn get position => integer().withDefault(const Constant(0))();
}

@DataClassName('TopicRow')
class Topics extends Table with SyncColumns {
  TextColumn get subjectId => text().references(Subjects, #id)();
  TextColumn get name => text()();
  IntColumn get position => integer().withDefault(const Constant(0))();
}

/// Objetivo de estudo. Só um fica ativo, mas a tabela aceita vários.
@DataClassName('GoalRow')
class Goals extends Table with SyncColumns {
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get catalogExamId => text().nullable()();
  TextColumn get area => text().nullable()();
  BoolColumn get essay => boolean().nullable()();
  IntColumn get durationMinutes => integer().nullable()();
  TextColumn get noticeHash => text().nullable()();
  TextColumn get exam => text()();
  TextColumn get role => text().nullable()();
  TextColumn get board => text().nullable()();
  DateTimeColumn get examDate => dateTime().nullable()();

  /// O usuário respondeu "ainda sem edital" (diferente de não ter respondido).
  BoolColumn get noNotice => boolean().withDefault(const Constant(false))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

/// Matéria escolhida num objetivo e o nível declarado nela.
@DataClassName('GoalSubjectRow')
class GoalSubjects extends Table with SyncColumns {
  TextColumn get goalId => text().references(Goals, #id)();
  TextColumn get subjectId => text().references(Subjects, #id)();
  TextColumn get level => text()();
}

class PracticeQuestions extends Table with SyncColumns {
  TextColumn get subjectKey => text()();
  TextColumn get subjectLabel => text()();
  TextColumn get topic => text()();
  TextColumn get payload => text()();
  BoolColumn get bookmarked => boolean().withDefault(const Constant(false))();
}

@TableIndex(name: 'attempts_question', columns: {#questionId})
class PracticeAttempts extends Table with SyncColumns {
  TextColumn get questionId => text().references(PracticeQuestions, #id)();
  TextColumn get selected => text()();
  TextColumn get expected => text()();
  TextColumn get mode => text()();
  IntColumn get answeredMillis => integer()();

  /// O aluno marcou "chutei": acerto assim não prova domínio.
  BoolColumn get guessed => boolean().withDefault(const Constant(false))();
}

/// Prova em andamento ou finalizada. [payload] guarda blocos e avisos.
@DataClassName('MockExamRow')
class MockExams extends Table with SyncColumns {
  TextColumn get kind => text()();
  TextColumn get title => text()();
  TextColumn get goalId => text().nullable()();

  /// Prova real de origem; nulo no simulado montado pelo app.
  TextColumn get sourceId => text().nullable()();

  /// Bloco do cronograma que abriu a prova.
  TextColumn get planBlock => text().nullable()();
  IntColumn get limitSeconds => integer()();
  IntColumn get elapsedSeconds => integer().withDefault(const Constant(0))();
  IntColumn get finishedMillis => integer().nullable()();
  TextColumn get payload => text()();
}

@DataClassName('MockAnswerRow')
@TableIndex(
  name: 'mock_answer_position',
  columns: {#mockId, #position},
  unique: true,
)
class MockAnswers extends Table with SyncColumns {
  TextColumn get mockId => text().references(MockExams, #id)();
  IntColumn get position => integer()();

  /// Nulo em questão anulada, que traz o texto em [content].
  TextColumn get questionId =>
      text().nullable().references(PracticeQuestions, #id)();
  TextColumn get content => text().nullable()();
  TextColumn get subjectKey => text()();
  IntColumn get block => integer()();

  /// Gabarito congelado na montagem; nulo é questão anulada.
  TextColumn get expected => text().nullable()();
  TextColumn get selected => text().nullable()();
  BoolColumn get guessed => boolean().withDefault(const Constant(false))();
  IntColumn get seconds => integer().withDefault(const Constant(0))();
}

@DataClassName('MaterialRow')
class StudyMaterials extends Table with SyncColumns {
  TextColumn get title => text()();
  IntColumn get size => integer()();
  BlobColumn get pdf => blob().nullable()();
  TextColumn get driveId => text().nullable()();
  TextColumn get ownerGoogleSub => text().nullable()();
  TextColumn get pendingDriveId => text().nullable()();
  BoolColumn get linkManaged => boolean().withDefault(const Constant(false))();
}

@DriftDatabase(
  tables: [
    Preferences,
    Subjects,
    Topics,
    Goals,
    GoalSubjects,
    PracticeQuestions,
    PracticeAttempts,
    MockExams,
    MockAnswers,
    StudyMaterials,
  ],
)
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
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seedCatalog();
    },
    onUpgrade: (m, from, to) => transaction(() async {
      if (from < 2) {
        await m.createTable(subjects);
        await m.createTable(topics);
        await m.createTable(goals);
        await m.createTable(goalSubjects);
      } else if (from == 2) {
        final existing = {
          for (final row in await customSelect(
            'PRAGMA table_info(goals)',
          ).get())
            row.read<String>('name'),
        };
        for (final column in [
          goals.source,
          goals.catalogExamId,
          goals.area,
          goals.essay,
          goals.durationMinutes,
          goals.noticeHash,
        ]) {
          if (!existing.contains(column.$name)) {
            await m.addColumn(goals, column);
          }
        }
      }
      if (from < 4) {
        await m.createTable(practiceQuestions);
        await m.createTable(practiceAttempts);
        await m.createIndex(attemptsQuestion);
      } else if (from == 4) {
        await m.addColumn(practiceAttempts, practiceAttempts.guessed);
      }
      if (from < 5) {
        await m.createTable(mockExams);
        await m.createTable(mockAnswers);
        await m.createIndex(mockAnswerPosition);
      }
      if (from == 6) {
        // Na v6 a posse era o UUID da conta; agora é o identificador do Google.
        await customStatement(
          'ALTER TABLE study_materials RENAME COLUMN owner_id TO owner_google_sub',
        );
        // A biblioteca inclui materiais sem dono até que a posse seja conhecida.
        await customStatement(
          'UPDATE study_materials SET owner_google_sub = NULL',
        );
      }
      if (from < 6) await m.createTable(studyMaterials);
      if (from < 5) await _seedCatalog();
    }),
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  Future<void> _seedCatalog() async {
    // Na v2 os tópicos já tinham UUIDs aleatórios.
    final existing = {
      for (final t in await select(topics).get()) (t.subjectId, t.name),
    };
    await batch((b) {
      for (final (i, (id, name, items)) in catalogSeed.indexed) {
        b.insert(
          subjects,
          SubjectsCompanion.insert(
            id: Value(id),
            name: name,
            position: Value(i),
          ),
          mode: InsertMode.insertOrIgnore,
        );
        for (final (j, topic) in items.indexed) {
          if (existing.contains((id, topic))) continue;
          b.insert(
            topics,
            TopicsCompanion.insert(
              id: Value(
                const Uuid().v5(Namespace.url.value, 'efetivei/$id/$topic'),
              ),
              subjectId: id,
              name: topic,
              position: Value(j),
            ),
            mode: InsertMode.insertOrIgnore,
          );
        }
      }
    });
  }

  Future<String?> readTheme() => readSetting('theme');
  Future<String?> readSetting(String key) async =>
      (await (select(preferences)
                ..where((t) => t.name.equals(key) & t.deletedAt.isNull()))
              .getSingleOrNull())
          ?.value;

  Future<void> saveTheme(String mode) => saveSetting('theme', mode);

  Future<void> recordBookmarkEdit(String questionId, DateTime now) async {
    final key = '$bookmarkEditPrefix$questionId';
    final previous = int.tryParse(await readSetting(key) ?? '') ?? 0;
    final stamp = now.millisecondsSinceEpoch;
    await saveSetting(
      key,
      (stamp > previous ? stamp : previous + 1).toString(),
    );
  }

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
