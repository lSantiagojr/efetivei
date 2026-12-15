import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../../core/actions/actions.dart';
import '../../../core/db/database.dart';
import '../../catalog/data/catalog_asset.dart';
import '../../goal/domain/goal.dart';
import '../../questions/data/practice_store.dart';
import '../domain/plan_edits.dart';
import '../domain/study_calendar.dart';
import 'local_planning.dart';

/// O formulário de objetivo reutiliza o UUID ao trocar de concurso ou cargo.
String planKey(Goal goal) =>
    'planner.v1.${sha256.convert(utf8.encode(jsonEncode([goal.id, goal.exam, goal.role, goal.catalogExamId, goal.noticeHash])))}';

typedef PlanSave = ({Goal goal, SavedPlan plan, int revision});
typedef PlanHistory = ({List<SavedPlan> windows, int revision});
typedef PlanInputs = ({Goal goal, PracticeSnapshot bank});

class PlanStore {
  PlanStore(this.db);
  final AppDatabase db;

  Future<PlanHistory> _read(Goal goal) async {
    final raw = await db.readSetting(planKey(goal));
    if (raw == null) return (windows: const <SavedPlan>[], revision: 0);
    final doc = jsonDecode(raw) as Map<String, dynamic>;
    final windows = [
      for (final item in doc['windows'] as List)
        SavedPlan.fromJson(item as Map<String, dynamic>),
    ];
    if (windows.any((p) => p.goalId != goal.id)) {
      throw const FormatException('Plano incompatível.');
    }
    return (
      windows: List<SavedPlan>.unmodifiable(windows),
      revision: doc['revision'] as int,
    );
  }

  Future<ActionResult<PlanHistory>> _save(PlanSave change) =>
      db.transaction(() async {
        final old = await _read(change.goal);
        if (old.revision != change.revision) {
          return const ActionFailure(
            RuleError(
              code: 'conflict',
              message: 'O plano mudou. Abra a prévia novamente.',
            ),
          );
        }
        final next = change.plan;
        final windows = old.windows.toList();
        if (windows.isNotEmpty) {
          final start = windows.last.startDate;
          if (start == next.startDate) {
            windows.removeLast();
          } else if (next.startDate.isBefore(
            start.add(const Duration(days: 7)),
          )) {
            return const ActionFailure(
              RuleError(code: 'dates', message: 'As semanas se sobrepõem.'),
            );
          }
        }
        windows.add(next);
        final revision = old.revision + 1;
        final value = jsonEncode({
          'revision': revision,
          'windows': [for (final window in windows) window.toJson()],
        });
        await db.saveSetting(planKey(change.goal), value);
        return ActionSuccess((
          windows: List<SavedPlan>.unmodifiable(windows),
          revision: revision,
        ));
      });

  void register(ActionRegistry registry) {
    const invalid = [
      ValidationIssue(
        code: 'plan',
        message: 'Confira o objetivo e o cronograma.',
      ),
    ];
    registry.register(
      AppAction<Goal, PlanHistory>(
        name: 'plan.read',
        validate: (g) => g.id == null ? invalid : const [],
        execute: (g) async => ActionSuccess(await _read(g)),
      ),
    );
    registry.register(
      AppAction<PlanSave, PlanHistory>(
        name: 'plan.save',
        validate: (p) =>
            p.goal.id == null ||
                p.plan.goalId != p.goal.id ||
                p.revision < 0 ||
                p.plan.blocks.any(
                  (b) =>
                      b.state == CalendarBlockState.planned &&
                      b.subjectKey != wholeExamKey &&
                      !p.goal.levels.containsKey(b.subjectKey),
                )
            ? invalid
            : const [],
        execute: _save,
      ),
    );
    registry.register(
      AppAction<PlanInputs, Map<String, StudyInventory>>(
        name: 'plan.inventory',
        validate: (p) => p.goal.levels.isEmpty ? invalid : const [],
        execute: (p) async {
          final selected = p.goal.levels.keys;
          final custom =
              await (db.select(db.subjects)..where(
                    (s) =>
                        s.id.isIn(selected) &
                        s.custom.equals(true) &
                        s.deletedAt.isNull(),
                  ))
                  .get();
          final syllabus = <String, List<String>>{};
          if (custom.isNotEmpty) {
            final rows =
                await (db.select(db.topics)
                      ..where(
                        (t) =>
                            t.subjectId.isIn(custom.map((s) => s.id)) &
                            t.deletedAt.isNull(),
                      )
                      ..orderBy([(t) => OrderingTerm.asc(t.position)]))
                    .get();
            for (final row in rows) {
              (syllabus[row.subjectId] ??= []).add(row.name);
            }
          }
          return ActionSuccess(
            localInventory(
              goal: p.goal,
              bank: p.bank,
              catalog: await loadExamCatalog(),
              syllabus: syllabus,
              customNames: {for (final row in custom) row.id: row.name},
            ),
          );
        },
      ),
    );
  }
}
