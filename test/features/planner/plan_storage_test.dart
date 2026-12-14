import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/data/plan_store.dart';
import 'package:efetivei/features/planner/domain/plan_controller.dart';
import 'package:efetivei/features/planner/domain/plan_edits.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 12, 14, 13), tue = DateTime.utc(2026, 12, 15);
  const goal = Goal(
    id: 'g1',
    exam: 'Concurso',
    role: 'A',
    levels: {'pt': SubjectLevel.medium},
  );
  final routine = (
    profile: StudyProfile(dailyMinutes: List.filled(7, 60)),
    fixedWeekdays: const <int, List<String>>{},
    reviewOnly: false,
  );
  final inventory = {
    'pt': StudyInventory(
      topics: {
        StudyActivity.theory: ['Leitura'],
        StudyActivity.questions: ['Crase'],
      },
    ),
  };
  final plan = buildPlan(
    goal: goal,
    routine: routine,
    now: monday,
    inventory: inventory,
  ).plan;
  final key = (date: monday, startMinute: 0);
  test('grava por objetivo, rejeita prévia antiga, restaura e conserva a semana anterior', () async {
    final temp = await Directory.systemTemp.createTemp('plan-');
    addTearDown(() => temp.delete(recursive: true));
    final file = File.fromUri(temp.uri.resolve('plan.db'));
    PlanController controller(AppDatabase db) {
      final reg = ActionRegistry();
      PlanStore(db).register(reg);
      return PlanController(reg, () {});
    }

    final db = AppDatabase(NativeDatabase(file));
    final first = controller(db), stale = controller(db);
    await first.load(goal);
    await stale.load(goal);
    expect(await first.save(goal, plan, 0), isTrue);
    expect(await stale.save(goal, plan, 0), isFalse);
    await db.close();
    final next = AppDatabase(NativeDatabase(file));
    addTearDown(next.close);
    final reopened = controller(next);
    await reopened.load(const Goal(id: 'g1', exam: 'Concurso', role: 'B'));
    expect(reopened.latest, isNull);
    await reopened.load(goal);
    expect(reopened.latest!.toJson(), plan.toJson());
    final following = buildPlan(
      goal: goal,
      routine: routine,
      now: monday.add(const Duration(days: 7)),
      inventory: inventory,
      previous: plan,
    ).plan;
    expect(await reopened.save(goal, following, 1), isTrue);
    await reopened.load(goal);
    expect(reopened.onDay(monday), isNotEmpty);
    expect(reopened.onDay(following.startDate), isNotEmpty);
  });
  test('serialização estrita, fixação, conclusão e recálculo com pausa', () {
    expect(
      SavedPlan.fromJson(jsonDecode(jsonEncode(plan))).toJson(),
      plan.toJson(),
    );
    expect(
      () => SavedPlan.fromJson({...plan.toJson(), 'startDate': '2026-02-30'}),
      throwsFormatException,
    );
    final fixed = setPlanBlockFixed(plan.blocks, key, fixed: true);
    expect(fixed.blocks.first.state, CalendarBlockState.fixed);
    expect(plan.blocks.first.state, CalendarBlockState.planned);
    final done = completePlanBlock(fixed.blocks, (date: tue, startMinute: 0));
    final saved = SavedPlan(
      goalId: 'g1',
      routine: routine,
      startDate: monday,
      blocks: done.blocks,
      nextCursor: 0,
    );
    final changed = buildPlan(
      goal: goal,
      routine: (
        profile: StudyProfile(dailyMinutes: List.filled(7, 0)),
        fixedWeekdays: routine.fixedWeekdays,
        reviewOnly: false,
      ),
      now: monday,
      inventory: inventory,
      previous: saved,
    );
    expect(changed.plan.blocks.map((b) => b.state), [
      CalendarBlockState.fixed,
      CalendarBlockState.completed,
    ]);
    expect(
      changed.issues.map((i) => i.kind),
      contains(CalendarIssueKind.outsideAvailability),
    );
  });
  test('adiamento realoca sem perder atividade e recusa data da prova', () {
    final src = plan.blocks.first;
    final other = StudyCalendarBlock(
      date: tue,
      startMinute: 0,
      subjectKey: 'pt',
      minutes: 60,
      activity: StudyActivity.freeStudy,
    );
    final list = [src, other];
    PlanEditResult move(DateTime? exam) => previewPostponePlanBlock(
      list,
      key,
      destination: tue,
      startDate: monday,
      today: monday,
      routine: routine,
      examDate: exam,
    );
    expect(move(tue).conflict, isNotNull);
    expect(move(tue).blocks, list);
    final changed = move(null);
    expect(changed.conflict, isNull);
    expect(changed.blocks.first.date, tue);
    expect(changed.blocks.last.date, tue.add(const Duration(days: 1)));
    expect(list.first.date, planDay(monday));
  });

  test('semana cheia exige prévia para trocar e respeita blocos fixados', () {
    StudyCalendarBlock item(int day, String topic, CalendarBlockState state) =>
        StudyCalendarBlock(
          date: DateTime(2026, 12, day),
          startMinute: 0,
          minutes: 60,
          subjectKey: 'pt',
          activity: StudyActivity.theory,
          topic: topic,
          state: state,
        );
    final blocks = [
      for (var i = 14; i <= 20; i++)
        item(i, 'Tema $i', CalendarBlockState.planned),
    ];
    PlanEditResult move(bool swap) => previewPostponePlanBlock(
      blocks,
      key,
      destination: tue,
      startDate: monday,
      today: monday,
      routine: routine,
      allowSwap: swap,
    );
    expect(move(false).conflict, PlanEditConflict.insufficientSpace);
    expect(move(true).blocks.first.topic, 'Tema 15');
    expect(move(true).blocks[1].topic, 'Tema 14');
    blocks[1] = item(15, 'Tema 15', CalendarBlockState.fixed);
    expect(move(true).conflict, PlanEditConflict.insufficientSpace);
    expect(blocks.first.topic, 'Tema 14');
  });
}
