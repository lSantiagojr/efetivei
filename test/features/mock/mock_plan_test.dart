import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/mock/data/mock_store.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/planner/data/local_planning.dart';
import 'package:efetivei/features/planner/domain/plan_controller.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 12, 15, 12);
  final goal = Goal(
    id: 'g',
    exam: 'Prefeitura de Boa Viagem',
    catalogExamId: 'prefeitura-boa-viagem-psicopedagogo',
    essay: true,
    examDate: DateTime.utc(2027, 1, 17),
    levels: const {
      'pt': SubjectLevel.medium,
      'mtm': SubjectLevel.medium,
      'atu': SubjectLevel.medium,
      'ped': SubjectLevel.medium,
    },
  );
  final routine = (
    profile: StudyProfile(dailyMinutes: List.filled(7, 240)),
    fixedWeekdays: const <int, List<String>>{},
    reviewOnly: false,
  );

  Future<PlanPreview> planAfter(double ptRate, double otherRate) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final r = ActionRegistry();
    PracticeStore(db, () => now).register(r);
    MockStore(db, () => now).register(r);
    Future<T> ok<T>(String name, Object? input) async =>
        (await r.run(name, input) as ActionSuccess).value as T;

    var bank = await ok<PracticeSnapshot>('practice.open', true);
    final items = [
      for (final key in ['pt', 'mtm'])
        for (final q
            in bank.questions.where((q) => q.subjectKey == key).take(20))
          MockItem(subjectKey: key, block: 0, questionId: q.id, expected: 'A'),
    ];
    final mock = await ok<MockSession>(
      'mock.start',
      MockDraft(
        kind: MockKind.diagnostic,
        title: 'Diagnóstico',
        minutes: 60,
        blocks: const [MockBlock('Gerais')],
        items: items,
      ),
    );
    for (final (i, item) in items.indexed) {
      final rate = item.subjectKey == 'pt' ? ptRate : otherRate;
      await ok<bool>('mock.save', (
        mockId: mock.id,
        position: i,
        selected: i % 20 < rate * 20 ? 'A' : 'B',
        guessed: false,
        seconds: 60,
        elapsed: (i + 1) * 60,
      ));
    }
    await ok<MockSession>('mock.finish', mock.id);
    bank = await ok<PracticeSnapshot>('practice.open', true);
    return buildPlan(
      goal: goal,
      routine: routine,
      now: now,
      inventory: localInventory(
        goal: goal,
        bank: bank,
        catalog: await loadExamCatalog(),
      ),
    );
  }

  int minutes(PlanPreview plan, String key) => plan.plan.blocks
      .where((b) => b.subjectKey == key)
      .fold(0, (sum, b) => sum + b.minutes);

  test('ir mal numa matéria no simulado dá mais tempo a ela', () async {
    final bad = await planAfter(0.2, 0.9);
    final good = await planAfter(0.9, 0.9);
    expect(minutes(bad, 'pt'), greaterThan(minutes(good, 'pt')));
    final reversed = await planAfter(0.9, 0.2);
    expect(minutes(reversed, 'mtm'), greaterThan(minutes(good, 'mtm')));
  });

  test('o app agenda simulado quando há questões para montar', () async {
    final plan = await planAfter(0.5, 0.5);
    final blocks = plan.plan.blocks.where(
      (b) => b.activity == StudyActivity.mockExam,
    );
    expect(blocks, isNotEmpty);
    expect(blocks.every((b) => b.subjectKey == wholeExamKey), isTrue);
  });
}
