import 'package:drift/drift.dart';

import '../../../core/actions/actions.dart';
import '../../../core/db/database.dart';
import '../../catalog/domain/exam_catalog.dart';
import '../../edital/domain/notice.dart';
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
      source: GoalOrigin.values.byName(row.source),
      catalogExamId: row.catalogExamId,
      area: row.area,
      essay: row.essay,
      durationMinutes: row.durationMinutes,
      noticeHash: row.noticeHash,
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
    final subjectIds = <String, String>{};
    final options = await subjects();
    for (final draft in goal.draftSubjects.entries) {
      subjectIds[draft.key] = await _ensureSubject(draft.value, options);
    }
    final levels = {
      for (final pick in goal.levels.entries)
        subjectIds[pick.key] ?? pick.key: pick.value,
    };
    final data = GoalsCompanion(
      source: Value(goal.source.name),
      catalogExamId: Value(goal.catalogExamId),
      area: Value(goal.area),
      essay: Value(goal.essay),
      durationMinutes: Value(goal.durationMinutes),
      noticeHash: Value(goal.noticeHash),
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
    for (final removed in old.keys.where((k) => !levels.containsKey(k))) {
      await (db.update(db.goalSubjects)..where(
            (t) =>
                t.goalId.equals(id) &
                t.subjectId.equals(removed) &
                t.deletedAt.isNull(),
          ))
          .write(
            GoalSubjectsCompanion(
              deletedAt: Value(stamp),
              updatedAt: Value(stamp),
            ),
          );
    }
    for (final MapEntry(key: subject, value: level) in levels.entries) {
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
        final previous =
            await (db.select(db.goalSubjects)
                  ..where(
                    (t) => t.goalId.equals(id) & t.subjectId.equals(subject),
                  )
                  ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
                  ..limit(1))
                .getSingleOrNull();
        if (previous != null) {
          await (db.update(
            db.goalSubjects,
          )..where((t) => t.id.equals(previous.id))).write(
            GoalSubjectsCompanion(
              deletedAt: const Value(null),
              level: Value(level.name),
              updatedAt: Value(stamp),
            ),
          );
          continue;
        }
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

  Future<List<String>> ensureSubjects(Imports batch) =>
      db.transaction(() async {
        final all = await subjects();
        final ids = <String>{};
        for (final item in batch.items) {
          ids.add(
            await _ensureSubject(
              SubjectDraft(
                item.name,
                item.topics,
                catalogId: batch.custom ? null : item.id,
              ),
              all,
            ),
          );
        }
        return ids.toList();
      });

  Future<String> _ensureSubject(
    SubjectDraft draft,
    List<SubjectOption> all,
  ) async {
    final option = draft.option(all);
    var id = option.id;
    if (!all.any((s) => s.id == id)) {
      if (draft.custom) {
        final added = await addSubject(option.name);
        id = added.id;
        all.add(added);
      } else {
        final inserted = await db
            .into(db.subjects)
            .insertReturningOrNull(
              SubjectsCompanion.insert(
                id: Value(id),
                name: option.name,
                position: Value(all.length),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        if (inserted != null) all.add(option);
      }
    }
    final topics = await (db.select(
      db.topics,
    )..where((t) => t.subjectId.equals(id))).get();
    final known = topics.map((t) => fold(t.name)).toSet();
    await db.batch((b) {
      for (final topic in draft.topics) {
        if (known.add(fold(topic))) {
          b.insert(
            db.topics,
            TopicsCompanion.insert(
              subjectId: id,
              name: cleanText(topic),
              position: Value(known.length - 1),
            ),
          );
        }
      }
    });
    return id;
  }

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

typedef Imports = ({bool custom, List<CatalogSubject> items});
String _norm(String s) => s.trim().toLowerCase();

ValidationIssue _issue(String field, String message) =>
    ValidationIssue(code: 'invalid', message: message, field: field);

/// Ações do objetivo: `goal.save`, `subject.add` e `onboarding.finish`.
ActionRegistry goalRegistry(GoalRepository repo, [ActionRegistry? into]) {
  final registry = into ?? ActionRegistry();
  registry
    ..register(
      AppAction<Imports, List<String>>(
        name: 'catalog.ensure_subjects',
        validate: (batch) => [
          if (batch.custom && batch.items.length > 40 ||
              batch.items.any(
                (m) => SubjectDraft(
                  m.name,
                  m.topics,
                  catalogId: batch.custom ? null : m.id,
                ).invalid,
              ))
            _issue('subjects', 'Confira as matérias e os tópicos.'),
        ],
        execute: (batch) async =>
            ActionSuccess(await repo.ensureSubjects(batch)),
      ),
    )
    ..register(
      AppAction<Goal, String>(
        name: 'goal.save',
        validate: (g) async {
          final known = {for (final s in await repo.subjects()) s.id};
          known.addAll(g.draftSubjects.keys);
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
              (
                'exam',
                check(
                  g.exam,
                  'o concurso',
                  'exam',
                  g.source == GoalOrigin.manual ? 3 : 2,
                  g.source == GoalOrigin.manual ? 120 : 200,
                ),
              ),
              (
                'role',
                check(
                  g.role,
                  'o cargo',
                  'role',
                  g.source == GoalOrigin.manual ? 3 : 2,
                  g.source == GoalOrigin.manual ? 120 : 200,
                ),
              ),
              (
                'board',
                check(
                  g.board,
                  'a banca',
                  'board',
                  2,
                  g.source == GoalOrigin.manual ? 60 : 200,
                ),
              ),
            ])
              if (problem != null) _issue(field, problem),
            if (g.durationMinutes != null &&
                (g.durationMinutes! <= 0 || g.durationMinutes! > 1440))
              _issue('duration', 'Duração inválida.'),
            if (g.noticeHash != null && !validHash(g.noticeHash!))
              _issue('hash', 'Edital inválido.'),
            if (g.source == GoalOrigin.edital && g.noticeHash == null)
              _issue('hash', 'Falta o identificador do edital.'),
            if (g.source == GoalOrigin.catalog &&
                    (g.catalogExamId ?? '').isEmpty ||
                g.source == GoalOrigin.general && g.catalogExamId != null ||
                [g.area, g.catalogExamId].whereType<String>().any(
                  (s) =>
                      s.length > 200 ||
                      cleanText(s) != s ||
                      s.contains(RegExp('[<>]')),
                ))
              _issue('source', 'Confira a área e o concurso.'),
            if (g.noNotice && g.examDate != null)
              _issue('examDate', 'Escolha a data ou "ainda sem edital".'),
            if (g.levels.keys.any((id) => !known.contains(id)))
              _issue('subjects', 'Matéria desconhecida.'),
            if (g.draftSubjects.values.any((draft) => draft.invalid))
              _issue('subjects', 'Confira as matérias e os tópicos.'),
          ];
        },
        execute: (g) async => ActionSuccess(
          await repo.saveGoal(
            Goal(
              source: g.source,
              catalogExamId: g.catalogExamId,
              area: g.area,
              essay: g.essay,
              durationMinutes: g.durationMinutes,
              noticeHash: g.noticeHash,
              exam: cleanText(g.exam),
              role: g.role == null ? null : cleanText(g.role!),
              board: g.board == null ? null : cleanText(g.board!),
              examDate: g.examDate,
              noNotice: g.noNotice,
              levels: g.levels,
              draftSubjects: g.draftSubjects,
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
