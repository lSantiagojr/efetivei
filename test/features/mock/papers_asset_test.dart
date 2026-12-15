import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/mock/data/mock_store.dart';
import 'package:efetivei/features/mock/domain/exam_paper.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('as provas do app abrem inteiras, com figuras e nota', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final r = ActionRegistry();
    final now = DateTime.utc(2026, 12, 15, 12);
    PracticeStore(db, () => now).register(r);
    MockStore(db, () => now).register(r);
    Future<T> ok<T>(String name, Object? input) async =>
        (await r.run(name, input) as ActionSuccess).value as T;

    final bank = await ok<PracticeSnapshot>('practice.open', true);
    final papers = decodePapers(await rootBundle.loadString(papersAsset));
    expect(papers, hasLength(2));
    for (final paper in papers) {
      final draft = paperDraft(paper, bank)!;
      expect(draft.items, hasLength(60));
      expect(draft.items.where((i) => i.annulled), hasLength(2));

      var session = await ok<MockSession>('mock.start', draft);
      for (final e in session.entries.where((e) => !e.item.annulled)) {
        await ok<bool>('mock.save', (
          mockId: session.id,
          position: e.position,
          selected: e.item.expected,
          guessed: false,
          seconds: 60,
          elapsed: (e.position + 1) * 60,
        ));
      }
      session = await ok<MockSession>('mock.finish', session.id);
      final total = MockResult(session).total;
      expect((total.correct, total.total, total.annulled), (58, 58, 2));
    }
    final figures = {
      for (final q in bank.questions)
        ?RegExp(r'"figure":"([^"]+)"').firstMatch(q.payload)?[1],
    };
    expect(figures, hasLength(5));
    for (final path in figures) {
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(0));
    }
  });
}
