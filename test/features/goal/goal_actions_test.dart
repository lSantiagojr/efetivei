import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/goal/data/goal_repository.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late GoalRepository repo;
  late ActionRegistry actions;
  final clock = DateTime.utc(2026, 12, 12, 10);
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = GoalRepository(db, () => clock);
    actions = goalRegistry(repo);
  });
  tearDown(() => db.close());

  test('banco novo já traz o catálogo com tópicos', () async {
    final subjects = await repo.subjects();
    expect(subjects.first.name, 'Português');
    expect(subjects.map((s) => s.id), containsAll(['pt', 'dc', 'inf']));
    expect(await db.topics.count().getSingle(), greaterThan(15));
  });

  test('goal.save valida antes de gravar', () async {
    for (final bad in [
      const Goal(exam: '  '),
      const Goal(exam: 'TRT', levels: {'xx': SubjectLevel.easy}),
      Goal(exam: 'TRT', examDate: clock, noNotice: true),
      const Goal(exam: 'TRT', board: ' '),
      const Goal(exam: 'sim'),
      const Goal(exam: '<script>alert(1)</script>'),
      const Goal(exam: 'TRT', role: '???'),
    ]) {
      expect(await actions.run('goal.save', bad), isA<ActionFailure>());
    }
    expect(await repo.activeGoal(), isNull);
  });

  test('goal.save cria e depois atualiza o mesmo objetivo', () async {
    await actions.run(
      'goal.save',
      const Goal(
        exam: ' INSS ',
        levels: {'pt': SubjectLevel.medium, 'inf': SubjectLevel.never},
      ),
    );
    final first = (await repo.activeGoal())!;
    expect(first.exam, 'INSS');
    expect(first.missing(GoalField.values), [
      GoalField.board,
      GoalField.examDate,
      GoalField.role,
    ]);
    await actions.run(
      'goal.save',
      Goal(
        exam: 'INSS',
        role: 'Técnico',
        board: 'Cebraspe',
        examDate: DateTime(2027, 5, 2),
        levels: const {'pt': SubjectLevel.hard, 'dc': SubjectLevel.easy},
      ),
    );
    final second = (await repo.activeGoal())!;
    expect(second.id, first.id);
    expect(second.title, 'INSS · Técnico');
    expect(second.levels, {'pt': SubjectLevel.hard, 'dc': SubjectLevel.easy});
    expect(second.missing(GoalField.values), isEmpty);
    expect(await db.goals.count().getSingle(), 1);
    // A matéria removida fica com apagado lógico, não some do banco.
    final inf = await (db.select(
      db.goalSubjects,
    )..where((t) => t.subjectId.equals('inf'))).getSingle();
    expect(inf.deletedAt, isNotNull);
  });

  test('"ainda sem edital" conta como data respondida', () {
    const goal = Goal(exam: 'PC', noNotice: true);
    expect(goal.missing([GoalField.examDate]), isEmpty);
    expect(goal.boardLabel, generalBoard);
  });

  test('subject.add cria matéria própria e recusa repetida', () async {
    final added = await actions.run('subject.add', ' Contabilidade ');
    expect(added, isA<ActionSuccess>());
    final subjects = await repo.subjects();
    expect(subjects.last.name, 'Contabilidade');
    expect(subjects.last.custom, isTrue);
    expect(subjects.last.id.length, 36);
    for (final bad in ['contabilidade', '', 'português', '<b>x</b>']) {
      expect(await actions.run('subject.add', bad), isA<ActionFailure>());
    }
  });

  test('onboarding.finish marca o primeiro acesso como visto', () async {
    expect(await repo.onboardingSeen(), isFalse);
    await actions.run('onboarding.finish', OnboardingOutcome.skipped);
    expect(await repo.onboardingSeen(), isTrue);
  });

  test('banco v1 migra para v2 sem perder as preferências', () async {
    final dir = await Directory.systemTemp.createTemp('efetivei-v1-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('v1.sqlite'));
    var first = true;
    final migrated = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (!first) return;
          first = false;
          // Schema exato da versão 1, com uma preferência gravada.
          raw.execute('''
            CREATE TABLE "preferences" ("id" TEXT NOT NULL,
            "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL,
            "deleted_at" INTEGER NULL, "name" TEXT NOT NULL UNIQUE,
            "value" TEXT NOT NULL, PRIMARY KEY ("id"));
            INSERT INTO preferences VALUES
              ('a1b2', 1765500000, 1765500000, NULL, 'theme', 'dark');
            PRAGMA user_version = 1;
          ''');
        },
      ),
    );
    addTearDown(migrated.close);
    expect(await migrated.readTheme(), 'dark');
    expect(
      (await migrated.select(migrated.preferences).getSingle()).id,
      'a1b2',
    );
    final repo = GoalRepository(migrated, () => clock);
    expect((await repo.subjects()).length, greaterThan(10));
    expect(await repo.onboardingSeen(), isFalse);
    expect(
      await goalRegistry(repo).run('goal.save', const Goal(exam: 'TRT')),
      isA<ActionSuccess>(),
    );
  });

  test('objetivo persiste ao reabrir o banco', () async {
    final dir = await Directory.systemTemp.createTemp('efetivei-goal-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('goal.sqlite'));
    final db1 = AppDatabase(NativeDatabase(file));
    try {
      final r = goalRegistry(GoalRepository(db1, () => clock));
      await r.run('subject.add', 'Contabilidade');
      final custom = (await GoalRepository(db1, () => clock).subjects()).last;
      await r.run(
        'goal.save',
        Goal(
          exam: 'Receita',
          board: 'FGV',
          levels: {custom.id: SubjectLevel.never},
        ),
      );
      await r.run('onboarding.finish', OnboardingOutcome.done);
    } finally {
      await db1.close();
    }
    final db2 = AppDatabase(NativeDatabase(file));
    addTearDown(db2.close);
    final repo2 = GoalRepository(db2, () => clock);
    final goal = (await repo2.activeGoal())!;
    expect(goal.exam, 'Receita');
    expect(goal.board, 'FGV');
    expect(goal.levels.values.single, SubjectLevel.never);
    expect(await repo2.onboardingSeen(), isTrue);
    expect((await repo2.subjects()).where((s) => s.custom).length, 1);
  });
}
