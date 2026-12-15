import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/mock/data/mock_store.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/planner/data/local_planning.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final time = DateTime.utc(2026, 12, 15, 12);

  ActionRegistry actions(AppDatabase db) {
    final r = ActionRegistry();
    MockStore(db, () => time).register(r);
    PracticeStore(db, () => time).register(r);
    return r;
  }

  Future<T> ok<T>(ActionRegistry r, String name, Object? input) async =>
      (await r.run(name, input) as ActionSuccess).value as T;

  Future<void> addQuestions(AppDatabase db, int count) async {
    for (var i = 0; i < count; i++) {
      await db
          .into(db.practiceQuestions)
          .insert(
            PracticeQuestionsCompanion.insert(
              id: Value('q$i'),
              subjectKey: 'pt',
              subjectLabel: 'Português',
              topic: 'Crase',
              payload: '{"answer":"A","options":{"A":"a","B":"b"}}',
            ),
          );
    }
  }

  MockDraft draft(int count) => MockDraft(
    kind: MockKind.mini,
    title: 'Teste',
    minutes: 10,
    blocks: const [MockBlock('Gerais', minimum: 2)],
    items: [
      for (var i = 0; i < count; i++)
        MockItem(subjectKey: 'pt', block: 0, questionId: 'q$i', expected: 'A'),
      const MockItem(
        subjectKey: 'pt',
        block: 0,
        content: {'prompt': 'Anulada', 'options': <String, String>{}},
      ),
    ],
  );

  MockSave save(
    String id,
    int position,
    String? choice, {
    bool guessed = false,
    int seconds = 30,
    int elapsed = 30,
  }) => (
    mockId: id,
    position: position,
    selected: choice,
    guessed: guessed,
    seconds: seconds,
    elapsed: elapsed,
  );

  test('migra v4 sem perder respostas e cria as tabelas do simulado', () async {
    final temp = await Directory.systemTemp.createTemp('mock-v4-');
    addTearDown(() => temp.delete(recursive: true));
    final file = File.fromUri(temp.uri.resolve('db.sqlite'));
    final old = AppDatabase(NativeDatabase(file));
    await addQuestions(old, 1);
    await old.customStatement('drop table mock_answers');
    await old.customStatement('drop table mock_exams');
    await old.customStatement(
      'alter table practice_attempts drop column guessed',
    );
    await old.customStatement(
      "insert into practice_attempts (id, question_id, selected, expected, "
      "mode, answered_millis) values ('a1', 'q0', 'B', 'A', 'practice', 5)",
    );
    await old.customStatement('pragma user_version=4');
    await old.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final kept = await db.select(db.practiceAttempts).getSingle();
    expect((kept.id, kept.selected, kept.guessed), ('a1', 'B', false));
    expect(await db.select(db.mockExams).get(), isEmpty);
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE name='mock_answer_position'",
        )
        .get();
    expect(indexes, hasLength(1));
  });

  test('fechar no meio mantém respostas e tempo', () async {
    final temp = await Directory.systemTemp.createTemp('mock-open-');
    addTearDown(() => temp.delete(recursive: true));
    final file = File.fromUri(temp.uri.resolve('db.sqlite'));
    final first = AppDatabase(NativeDatabase(file));
    await addQuestions(first, 2);
    var r = actions(first);
    final started = await ok<MockSession>(r, 'mock.start', draft(2));
    await ok<bool>(
      r,
      'mock.save',
      save(started.id, 1, 'B', guessed: true, elapsed: 90),
    );
    // Gravação atrasada não devolve tempo.
    await ok<bool>(r, 'mock.save', save(started.id, 0, 'A', elapsed: 40));
    await first.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    r = actions(db);
    final back = (await ok<List<MockSession>>(r, 'mock.list', true)).single;
    expect(back.finished, isFalse);
    expect(back.remainingSeconds, 510);
    expect([for (final e in back.entries) e.selected], ['A', 'B', null]);
    expect(back.entries[1].guessed, isTrue);
    expect(back.entries[2].item.content!['prompt'], 'Anulada');
    expect(await r.run('mock.start', draft(1)), isA<ActionFailure>());
  });

  test('finalizar duas vezes grava uma vez só', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await addQuestions(db, 4);
    final r = actions(db);
    final id = (await ok<MockSession>(r, 'mock.start', draft(4))).id;
    await ok<bool>(r, 'mock.save', save(id, 0, 'A'));
    await ok<bool>(r, 'mock.save', save(id, 1, 'A', guessed: true));
    await ok<bool>(r, 'mock.save', save(id, 2, null));
    final done = await ok<MockSession>(r, 'mock.finish', id);
    await ok<MockSession>(r, 'mock.finish', id);

    final total = MockResult(done).total;
    expect((total.total, total.correct, total.blank), (4, 2, 2));
    expect((total.guessedCorrect, total.annulled), (1, 1));
    expect(MockResult(done).reachedMinimums, isTrue);

    final attempts = await db.select(db.practiceAttempts).get();
    // A posição 3 nunca foi vista e a 4 foi anulada.
    expect(attempts, hasLength(3));
    expect([for (final a in attempts) a.mastered], [true, false, false]);
    expect(await r.run('mock.save', save(id, 0, 'B')), isA<ActionFailure>());
  });

  test('o resultado do simulado entra no desempenho do plano', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final r = actions(db);
    var bank = await ok<PracticeSnapshot>(r, 'practice.open', true);
    final rows = bank.questions.where((q) => q.subjectKey == 'pt').take(10);
    final mock = await ok<MockSession>(
      r,
      'mock.start',
      MockDraft(
        kind: MockKind.mini,
        title: 'Português',
        minutes: 30,
        blocks: const [MockBlock('Gerais')],
        items: [
          for (final q in rows)
            MockItem(
              subjectKey: 'pt',
              block: 0,
              questionId: q.id,
              expected: 'A',
            ),
        ],
      ),
    );
    for (var i = 0; i < 10; i++) {
      await ok<bool>(r, 'mock.save', save(mock.id, i, i < 3 ? 'A' : 'B'));
    }
    await ok<MockSession>(r, 'mock.finish', mock.id);
    bank = await ok<PracticeSnapshot>(r, 'practice.open', true);
    final stock = localInventory(
      goal: const Goal(exam: 'Teste', levels: {'pt': SubjectLevel.medium}),
      bank: bank,
      catalog: await loadExamCatalog(),
    )['pt']!;
    expect((stock.attempted, stock.correct), (10, 3));
  });
}
