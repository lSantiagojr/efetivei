import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/actions/actions.dart';
import '../../../core/db/database.dart';
import '../domain/mock_exam.dart';

/// [selected] nulo deixa em branco. [seconds] e [elapsed] são totais, não
/// acréscimos, para que salvar duas vezes não conte o tempo em dobro.
typedef MockSave = ({
  String mockId,
  int position,
  String? selected,
  bool guessed,
  int seconds,
  int elapsed,
});

const mockMode = 'mock';

class MockStore {
  MockStore(this.db, this.clock);
  final AppDatabase db;
  final DateTime Function() clock;

  Future<MockSession?> _read(String id) async {
    final row = await (db.select(
      db.mockExams,
    )..where((m) => m.id.equals(id) & m.deletedAt.isNull())).getSingleOrNull();
    return row == null ? null : _session(row);
  }

  Future<MockSession> _session(MockExamRow row) async {
    final answers =
        await (db.select(db.mockAnswers)
              ..where((a) => a.mockId.equals(row.id) & a.deletedAt.isNull())
              ..orderBy([(a) => OrderingTerm.asc(a.position)]))
            .get();
    final payload = jsonDecode(row.payload) as Map<String, Object?>;
    final finished = row.finishedMillis;
    return MockSession(
      id: row.id,
      kind: MockKind.values.byName(row.kind),
      title: row.title,
      limitSeconds: row.limitSeconds,
      elapsedSeconds: row.elapsedSeconds,
      sourceId: row.sourceId,
      goalId: row.goalId,
      planBlock: row.planBlock,
      startedAt: row.createdAt,
      finishedAt: finished == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(finished),
      notices: (payload['notices']! as List).cast<String>(),
      blocks: [
        for (final b in payload['blocks']! as List)
          MockBlock.fromJson(b as Map<String, Object?>),
      ],
      entries: [
        for (final a in answers)
          MockEntry(
            position: a.position,
            selected: a.selected,
            guessed: a.guessed,
            seconds: a.seconds,
            item: MockItem(
              subjectKey: a.subjectKey,
              block: a.block,
              questionId: a.questionId,
              expected: a.expected,
              content: a.content == null
                  ? null
                  : jsonDecode(a.content!) as Map<String, Object?>,
            ),
          ),
      ],
    );
  }

  Future<ActionResult<MockSession>> _start(MockDraft draft) => db.transaction(
    () async {
      final open = await (db.select(
        db.mockExams,
      )..where((m) => m.finishedMillis.isNull() & m.deletedAt.isNull())).get();
      if (open.isNotEmpty) {
        return const ActionFailure(
          RuleError(code: 'open', message: 'Há um simulado em andamento.'),
        );
      }
      final id = const Uuid().v4(), now = Value(clock());
      await db
          .into(db.mockExams)
          .insert(
            MockExamsCompanion.insert(
              id: Value(id),
              kind: draft.kind.name,
              title: draft.title,
              goalId: Value(draft.goalId),
              sourceId: Value(draft.sourceId),
              planBlock: Value(draft.planBlock),
              limitSeconds: draft.minutes * 60,
              payload: jsonEncode({
                'notices': draft.notices,
                'blocks': [for (final b in draft.blocks) b.toJson()],
              }),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.batch((batch) {
        for (final (i, item) in draft.items.indexed) {
          batch.insert(
            db.mockAnswers,
            MockAnswersCompanion.insert(
              mockId: id,
              position: i,
              questionId: Value(item.questionId),
              content: Value(
                item.content == null ? null : jsonEncode(item.content),
              ),
              subjectKey: item.subjectKey,
              block: item.block,
              expected: Value(item.expected),
              createdAt: now,
              updatedAt: now,
            ),
          );
        }
      });
      return ActionSuccess((await _read(id))!);
    },
  );

  static const _closed = ActionFailure<bool>(
    RuleError(code: 'closed', message: 'Este simulado já foi encerrado.'),
  );

  Future<ActionResult<bool>> _save(MockSave input) => db.transaction(() async {
    final row =
        await (db.select(db.mockExams)
              ..where((m) => m.id.equals(input.mockId) & m.deletedAt.isNull()))
            .getSingleOrNull();
    if (row == null || row.finishedMillis != null) return _closed;
    final now = Value(clock());
    final changed =
        await (db.update(db.mockAnswers)..where(
              (a) =>
                  a.mockId.equals(row.id) & a.position.equals(input.position),
            ))
            .write(
              MockAnswersCompanion(
                selected: Value(input.selected),
                guessed: Value(input.guessed && input.selected != null),
                seconds: Value(input.seconds),
                updatedAt: now,
              ),
            );
    if (changed != 1) {
      return const ActionFailure(
        RuleError(code: 'missing', message: 'Questão indisponível.'),
      );
    }
    // Uma gravação atrasada não devolve tempo ao aluno.
    if (input.elapsed > row.elapsedSeconds) {
      await (db.update(db.mockExams)..where((m) => m.id.equals(row.id))).write(
        MockExamsCompanion(
          elapsedSeconds: Value(
            input.elapsed > row.limitSeconds ? row.limitSeconds : input.elapsed,
          ),
          updatedAt: now,
        ),
      );
    }
    return const ActionSuccess(true);
  });

  /// Encerra e copia as respostas para o histórico do treino, que alimenta o
  /// plano. Repetir devolve o mesmo resultado sem gravar de novo.
  Future<ActionResult<MockSession>> _finish(String id) =>
      db.transaction(() async {
        final session = await _read(id);
        if (session == null) {
          return const ActionFailure(
            RuleError(code: 'missing', message: 'Simulado indisponível.'),
          );
        }
        if (session.finished) return ActionSuccess(session);
        final now = clock();
        await db.batch((batch) {
          for (final e in session.entries) {
            final question = e.item.questionId;
            // Em branco só conta como erro se a questão chegou a ser vista.
            if (question == null ||
                e.item.annulled ||
                (e.blank && e.seconds == 0)) {
              continue;
            }
            batch.insert(
              db.practiceAttempts,
              PracticeAttemptsCompanion.insert(
                id: Value(const Uuid().v5(id, '${e.position}')),
                questionId: question,
                selected: e.selected ?? '',
                expected: e.item.expected!,
                mode: mockMode,
                guessed: Value(e.guessed),
                answeredMillis: now.millisecondsSinceEpoch,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
          }
        });
        await (db.update(db.mockExams)..where((m) => m.id.equals(id))).write(
          MockExamsCompanion(
            finishedMillis: Value(now.millisecondsSinceEpoch),
            updatedAt: Value(now),
          ),
        );
        return ActionSuccess((await _read(id))!);
      });

  Future<List<MockSession>> _list() async {
    final rows =
        await (db.select(db.mockExams)
              ..where((m) => m.deletedAt.isNull())
              ..orderBy([
                (m) => OrderingTerm.desc(m.createdAt),
                (m) => OrderingTerm.desc(m.rowId),
              ]))
            .get();
    return [for (final row in rows) await _session(row)];
  }

  /// Descarta uma prova em andamento, sem tocar no histórico.
  Future<ActionResult<bool>> _discard(String id) async {
    final now = Value(clock());
    final changed =
        await (db.update(db.mockExams)..where(
              (m) =>
                  m.id.equals(id) &
                  m.finishedMillis.isNull() &
                  m.deletedAt.isNull(),
            ))
            .write(MockExamsCompanion(deletedAt: now, updatedAt: now));
    return changed == 1 ? const ActionSuccess(true) : _closed;
  }

  void register(ActionRegistry registry) {
    const invalid = [
      ValidationIssue(code: 'mock', message: 'Dados do simulado inválidos.'),
    ];
    registry
      ..register(
        AppAction<MockDraft, MockSession>(
          name: 'mock.start',
          validate: (d) =>
              d.minutes > 0 &&
                  d.items.isNotEmpty &&
                  d.items.every(
                    (i) =>
                        i.block >= 0 &&
                        i.block < d.blocks.length &&
                        (i.annulled ? i.content != null : i.questionId != null),
                  )
              ? const []
              : invalid,
          execute: _start,
        ),
      )
      ..register(
        AppAction<MockSave, bool>(
          name: 'mock.save',
          validate: (s) => s.position >= 0 && s.seconds >= 0 && s.elapsed >= 0
              ? const []
              : invalid,
          execute: _save,
        ),
      )
      ..register(
        AppAction<String, MockSession>(
          name: 'mock.finish',
          validate: (_) => const [],
          execute: _finish,
        ),
      )
      ..register(
        AppAction<String, bool>(
          name: 'mock.discard',
          validate: (_) => const [],
          execute: _discard,
        ),
      )
      ..register(
        AppAction<bool, List<MockSession>>(
          name: 'mock.list',
          validate: (_) => const [],
          execute: (_) async => ActionSuccess(await _list()),
        ),
      );
  }
}
