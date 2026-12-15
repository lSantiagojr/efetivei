import '../../../core/actions/actions.dart';
import '../../goal/domain/goal.dart';
import '../../questions/data/practice_store.dart';
import '../data/plan_store.dart';
import 'plan_edits.dart';
import 'plan_routine.dart';
import 'study_calendar.dart';

DateTime planDay(DateTime local) =>
    DateTime.utc(local.year, local.month, local.day);
bool covers(SavedPlan plan, DateTime day) =>
    !planDay(day).isBefore(plan.startDate) &&
    planDay(day).isBefore(plan.startDate.add(const Duration(days: 7)));

typedef PlanPreview = ({SavedPlan plan, List<StudyCalendarIssue> issues});

PlanPreview buildPlan({
  required Goal goal,
  required PlanRoutine routine,
  required DateTime now,
  required Map<String, StudyInventory> inventory,
  SavedPlan? previous,
  Iterable<StudyCalendarBlock>? history,
}) {
  final today = planDay(now);
  final current = previous != null && covers(previous, today) ? previous : null;
  final start = current?.startDate ?? today;
  final remaining = 7 - today.difference(start).inDays;
  final old = current?.blocks ?? const <StudyCalendarBlock>[];
  final calendar = generateStudyCalendar(
    startDate: today,
    goal: goal,
    profile: routine.profile,
    inventory: inventory,
    days: remaining,
    cursor: current == null ? previous?.nextCursor ?? 0 : 0,
    fixedWeekdays: routine.fixedWeekdays,
    reviewOnly: routine.reviewOnly,
    reservations: old.where((b) => b.state != CalendarBlockState.planned),
    history: (history ?? previous?.blocks ?? const <StudyCalendarBlock>[])
        .where((b) => b.date.isBefore(today)),
  );
  final blocks = [
    for (final b in old)
      if (b.date.isBefore(today)) b,
    for (final day in calendar.days) ...day.blocks,
  ];
  return (
    plan: SavedPlan(
      goalId: goal.id!,
      routine: routine,
      startDate: start,
      blocks: blocks,
      nextCursor: calendar.nextCursor,
    ),
    issues: [for (final day in calendar.days) ...day.issues],
  );
}

class PlanController {
  PlanController(this.registry, this.notify);
  final ActionRegistry registry;
  final void Function() notify;
  bool loading = false, failed = false, busy = false;
  int _generation = 0;
  Goal? _goal;
  PlanHistory _history = (windows: const [], revision: 0);
  int get revision => _history.revision;
  SavedPlan? get latest => _history.windows.lastOrNull;

  /// Blocos de todas as semanas salvas, a memória do gerador.
  List<StudyCalendarBlock> get allBlocks => [
    for (final plan in _history.windows) ...plan.blocks,
  ];
  List<StudyCalendarBlock> onDay(DateTime date) {
    final day = planDay(date);
    for (final plan in _history.windows.reversed) {
      if (covers(plan, day)) {
        return plan.blocks.where((b) => b.date == day).toList();
      }
    }
    return [];
  }

  bool hasWindow(DateTime date) => _history.windows.any((p) => covers(p, date));

  void dispose() {
    _generation++;
  }

  Future<void> load(Goal? goal) async {
    final token = ++_generation;
    _goal = goal;
    _history = (windows: const [], revision: 0);
    loading = goal?.id != null;
    busy = false;
    failed = false;
    notify();
    if (!loading) return;
    final result = await registry.run('plan.read', goal);
    if (token != _generation) return;
    loading = false;
    if (result case ActionSuccess(:final value)) {
      _history = value as PlanHistory;
    } else {
      failed = true;
    }
    notify();
  }

  Future<Map<String, StudyInventory>?> inventory(Goal goal) async {
    if (busy || loading || failed || goal != _goal) return null;
    final token = _generation;
    busy = true;
    notify();
    try {
      final result = await registry.run('practice.open', true);
      if (result is! ActionSuccess || token != _generation) return null;
      final response = await registry.run('plan.inventory', (
        goal: goal,
        bank: result.value as PracticeSnapshot,
      ));
      if (response is! ActionSuccess || token != _generation) return null;
      return response.value as Map<String, StudyInventory>;
    } finally {
      if (token == _generation) {
        busy = false;
        notify();
      }
    }
  }

  Future<bool> save(Goal goal, SavedPlan plan, int expected) async {
    if (busy || failed || loading || _goal != goal || expected != revision) {
      return false;
    }
    final token = _generation;
    busy = true;
    notify();
    final result = await registry.run('plan.save', (
      goal: goal,
      plan: plan,
      revision: expected,
    ));
    if (token != _generation) return false;
    busy = false;
    if (result is ActionSuccess) _history = result.value as PlanHistory;
    notify();
    return result is ActionSuccess;
  }
}
