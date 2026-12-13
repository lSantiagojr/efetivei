import 'package:drift/drift.dart';

import '../../../core/actions/actions.dart';
import '../../../core/db/database.dart';
import '../domain/goal.dart';
import '../domain/goal_controller.dart';
import '../domain/text_input.dart';

const _onboardingKey = 'onboarding';

class GoalRepository implements GoalSource {
  GoalRepository(this.db, this.now);
  final AppDatabase db;
  final DateTime Function() now;

  @override
  Future<bool> onboardingSeen() async =>
      await db.readSetting(_onboardingKey) != null;

  @override
  Future<List<SubjectOption>> subjects() async {
    final rows =
        await (db.select(db.subjects)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm(expression: t.position)]))
            .get();
    return [
      for (final r in rows) SubjectOption(r.id, r.name, custom: r.custom),
    ];
  }

  @override
  Future<Goal?> activeGoal() async {
    final row =
        await (db.select(db.goals)
              ..where((t) => t.active & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
              ..limit(1))
            .getSingleOrNull();
    if (row == null) return null;
    final picks =
        await (db.select(db.goalSubjects)
              ..where((t) => t.goalId.equals(row.id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();
    return Goal(
      id: row.id,
      exam: row.exam,
      role: row.role,
      board: row.board,
      examDate: row.examDate,
      noNotice: row.noNotice,
      levels: {for (final p in picks) p.subjectId: SubjectLevel.parse(p.level)},
    );
  }

  Future<String> saveGoal(Goal goal) => db.transaction(() async {
    final stamp = now();
    final current = await activeGoal();
    final data = GoalsCompanion(
      exam: Value(goal.exam),
      role: Value(goal.role),
      board: Value(goal.board),
      examDate: Value(goal.examDate),
      noNotice: Value(goal.noNotice),
      updatedAt: Value(stamp),
    );
    final String id;
    if (current == null) {
      id = (await db.into(db.goals).insertReturning(data)).id;
    } else {
      id = current.id!;
      await (db.update(db.goals)..where((t) => t.id.equals(id))).write(data);
    }
    final old = current?.levels ?? const {};
    for (final removed in old.keys.where((k) => !goal.levels.containsKey(k))) {
      await (db.update(db.goalSubjects)
            ..where((t) => t.goalId.equals(id) & t.subjectId.equals(removed)))
          .write(GoalSubjectsCompanion(deletedAt: Value(stamp)));
    }
    for (final MapEntry(key: subject, value: level) in goal.levels.entries) {
      final changed =
          await (db.update(db.goalSubjects)..where(
                (t) =>
                    t.goalId.equals(id) &
                    t.subjectId.equals(subject) &
                    t.deletedAt.isNull(),
              ))
              .write(
                GoalSubjectsCompanion(
                  level: Value(level.name),
                  updatedAt: Value(stamp),
                ),
              );
      if (changed == 0) {
        await db
            .into(db.goalSubjects)
            .insert(
              GoalSubjectsCompanion.insert(
                goalId: id,
                subjectId: subject,
                level: level.name,
              ),
            );
      }
    }
    return id;
  });

  Future<SubjectOption> addSubject(String name) async {
    final count = await db.subjects.count().getSingle();
    final row = await db
        .into(db.subjects)
        .insertReturning(
          SubjectsCompanion.insert(
            name: name,
            custom: const Value(true),
            position: Value(count),
          ),
        );
    return SubjectOption(row.id, row.name, custom: true);
  }

  Future<void> finishOnboarding(OnboardingOutcome outcome) =>
      db.saveSetting(_onboardingKey, outcome.name);
}

String _norm(String s) => s.trim().toLowerCase();

ValidationIssue _issue(String field, String message) =>
    ValidationIssue(code: 'invalid', message: message, field: field);

/// Ações do objetivo: `goal.save`, `subject.add` e `onboarding.finish`.
ActionRegistry goalRegistry(GoalRepository repo, [ActionRegistry? into]) {
  final registry = into ?? ActionRegistry();
  registry
    ..register(
      AppAction<Goal, String>(
        name: 'goal.save',
        validate: (g) async {
          final known = {for (final s in await repo.subjects()) s.id};
          String? check(
            String? v,
            String what,
            String field,
            int min,
            int max,
          ) =>
              v == null ? null : nameProblem(v, what: what, min: min, max: max);
          return [
            for (final (field, problem) in [
              ('exam', check(g.exam, 'o concurso', 'exam', 3, 120)),
              ('role', check(g.role, 'o cargo', 'role', 3, 120)),
              ('board', check(g.board, 'a banca', 'board', 2, 60)),
            ])
              if (problem != null) _issue(field, problem),
            if (g.noNotice && g.examDate != null)
              _issue('examDate', 'Escolha a data ou "ainda sem edital".'),
            if (g.levels.keys.any((id) => !known.contains(id)))
              _issue('subjects', 'Matéria desconhecida.'),
          ];
        },
        execute: (g) async => ActionSuccess(
          await repo.saveGoal(
            Goal(
              exam: cleanText(g.exam),
              role: g.role == null ? null : cleanText(g.role!),
              board: g.board == null ? null : cleanText(g.board!),
              examDate: g.examDate,
              noNotice: g.noNotice,
              levels: g.levels,
            ),
          ),
        ),
      ),
    )
    ..register(
      AppAction<String, SubjectOption>(
        name: 'subject.add',
        validate: (name) async {
          final problem = nameProblem(name, what: 'a matéria', max: 60);
          if (problem != null) return [_issue('name', problem)];
          final n = _norm(cleanText(name));
          final taken = (await repo.subjects()).any((s) => _norm(s.name) == n);
          return [if (taken) _issue('name', 'Essa matéria já existe.')];
        },
        execute: (name) async =>
            ActionSuccess(await repo.addSubject(cleanText(name))),
      ),
    )
    ..register(
      AppAction<OnboardingOutcome, OnboardingOutcome>(
        name: 'onboarding.finish',
        validate: (_) => const [],
        execute: (o) async {
          await repo.finishOnboarding(o);
          return ActionSuccess(o);
        },
      ),
    );
  return registry;
}
