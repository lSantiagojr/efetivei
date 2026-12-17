import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../core/actions/actions.dart';
import '../../../core/db/database.dart';
import '../../catalog/data/catalog_asset.dart';
import '../../catalog/domain/exam_catalog.dart';
import '../domain/question_bank.dart';
import 'question_asset.dart';

const pilotAsset = 'assets/catalogo/piloto.json';
const papersAsset = 'assets/catalogo/provas.json';
const boaViagemAsset = 'assets/catalogo/boa_viagem.json';

typedef PracticeSubmission = ({
  String id,
  String questionId,
  String choice,
  String mode,
});
typedef BookmarkChange = ({String questionId, bool enabled});
typedef Pack = ({String catalog, List<String> files});

class _RoundWriteFailure implements Exception {
  const _RoundWriteFailure(this.error);
  final ActionError error;
}

/// Valida antes de iniciar a transação. IDs antigos não são reciclados.
List<PracticeQuestionsCompanion> _prepare(Pack pack) {
  final catalog = ExamCatalog.fromJson(jsonDecode(pack.catalog));
  final rows = <PracticeQuestionsCompanion>[];
  final ids = <String>{};
  for (final file in pack.files) {
    final bank = QuestionBank.decode(file, catalog);
    final raw = (jsonDecode(file)['questoes'] as List);
    if (raw.length != bank.questions.length) {
      throw const FormatException('Pacote com pendências.');
    }
    for (final (i, q) in bank.questions.indexed) {
      if (!Uuid.isValidUUID(fromString: q.id) || !ids.add(q.id)) {
        throw const FormatException('Identificador inválido ou duplicado.');
      }
      final item = raw[i] as Map;
      final label =
          catalog.subject(q.tag.subjectId ?? '')?.name ??
          item['disciplina'] as String;
      final source = item['fontes'][0];
      rows.add(
        PracticeQuestionsCompanion.insert(
          id: Value(q.id),
          subjectKey: q.tag.subjectId ?? 'local:$label',
          subjectLabel: label,
          topic: q.tag.topic ?? item['assunto'] as String,
          payload: jsonEncode({
            'prompt': q.prompt,
            'passage': q.passage,
            'options': q.options,
            'answer': q.answer,
            'explanation': q.explanation,
            'source': q.source,
            'style': q.style,
            'profiles': q.profileBlocks,
            'notice': source['situacao'],
            'figure': item['figura'],
            'exam': source['prova'],
            'reference': item['referencia'] ?? source['numero']?.toString(),
          }),
        ),
      );
    }
  }
  if (rows.isEmpty) throw const FormatException('Banco vazio.');
  return rows;
}

Future<Pack> bundledPractice() async => (
  catalog: await rootBundle.loadString(catalogAsset),
  files: await Future.wait([
    rootBundle.loadString(authoredAsset),
    rootBundle.loadString(pilotAsset),
    rootBundle.loadString(papersAsset),
    rootBundle.loadString(boaViagemAsset),
  ]),
);

class PracticeStore {
  PracticeStore(this.db, this.clock, {this.load = bundledPractice});
  final AppDatabase db;
  final DateTime Function() clock;
  final Future<Pack> Function() load;
  Future<void>? _initializing;
  bool _ready = false;

  Future<void> _ensure() async {
    if (_ready) return;
    try {
      await (_initializing ??= _import());
      _ready = true;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _import() async {
    final pack = await load();
    final version = await compute(_digest, pack);
    if (await db.readSetting('practice.pack') == version &&
        await db.practiceQuestions
                .count(where: (t) => t.deletedAt.isNull())
                .getSingle() >
            0) {
      return;
    }
    final rows = await compute(_prepare, pack);
    final stamp = Value(clock());
    await db.transaction(() async {
      await db
          .update(db.practiceQuestions)
          .write(
            PracticeQuestionsCompanion(deletedAt: stamp, updatedAt: stamp),
          );
      await db.batch((batch) {
        for (final row in rows) {
          batch.insert(
            db.practiceQuestions,
            row,
            onConflict: DoUpdate(
              (_) =>
                  row.copyWith(updatedAt: stamp, deletedAt: const Value(null)),
            ),
          );
        }
      });
      await db.saveSetting('practice.pack', version);
    });
  }

  static String _digest(Pack p) => sha256
      .convert(utf8.encode([p.catalog, ...p.files].join('\u0000')))
      .toString();

  Future<PracticeSnapshot> _snapshot() async {
    await _ensure();
    final rows = await (db.select(
      db.practiceQuestions,
    )..where((q) => q.deletedAt.isNull())).get();
    final attempts =
        await (db.select(db.practiceAttempts)
              ..where((a) => a.deletedAt.isNull())
              ..orderBy([
                (a) => OrderingTerm.desc(a.answeredMillis),
                (a) => OrderingTerm.desc(a.rowId),
              ]))
            .get();
    return PracticeSnapshot(rows, attempts);
  }

  Future<ActionResult<bool>> _answer(
    PracticeSubmission input, {
    bool guessed = false,
  }) => db.transaction(() => _writeAnswer(input, guessed: guessed));

  Future<ActionResult<bool>> _writeAnswer(
    PracticeSubmission input, {
    bool guessed = false,
  }) async {
    final previous = await (db.select(
      db.practiceAttempts,
    )..where((t) => t.id.equals(input.id))).getSingleOrNull();
    if (previous != null) {
      if (previous.questionId != input.questionId ||
          previous.selected != input.choice ||
          previous.mode != input.mode ||
          previous.guessed != guessed) {
        return const ActionFailure(
          RuleError(code: 'conflict', message: 'Tentativa já registrada.'),
        );
      }
      return ActionSuccess(previous.selected == previous.expected);
    }
    final q =
        await (db.select(db.practiceQuestions)..where(
              (q) => q.id.equals(input.questionId) & q.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (q == null) {
      return const ActionFailure(
        RuleError(code: 'missing', message: 'Questão indisponível.'),
      );
    }
    final data = jsonDecode(q.payload);
    if (!(data['options'] as Map).containsKey(input.choice)) {
      return const ActionFailure(
        RuleError(code: 'choice', message: 'Opção inválida.'),
      );
    }
    final now = clock();
    final expected = data['answer'] as String;
    await db
        .into(db.practiceAttempts)
        .insert(
          PracticeAttemptsCompanion.insert(
            id: Value(input.id),
            questionId: q.id,
            selected: input.choice,
            expected: expected,
            mode: input.mode,
            guessed: Value(guessed),
            answeredMillis: now.millisecondsSinceEpoch,
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return ActionSuccess(expected == input.choice);
  }

  Future<ActionResult<List<bool>>> _submitRound(
    List<PracticeSubmission> inputs,
  ) async {
    try {
      return await db.transaction(() async {
        final results = <bool>[];
        for (final input in inputs) {
          switch (await _writeAnswer(input)) {
            case ActionSuccess(:final value):
              results.add(value);
            case ActionFailure(:final error):
              throw _RoundWriteFailure(error);
          }
        }
        return ActionSuccess(results);
      });
    } on _RoundWriteFailure catch (failure) {
      return ActionFailure(failure.error);
    }
  }

  void register(ActionRegistry registry) {
    const invalid = [
      ValidationIssue(code: 'invalid', message: 'Dados de treino inválidos.'),
    ];
    bool valid(PracticeSubmission p) =>
        Uuid.isValidUUID(fromString: p.id) &&
        p.questionId.isNotEmpty &&
        const {'practice', 'errors', 'favorites', 'sala'}.contains(p.mode);
    registry.register(
      AppAction<bool, PracticeSnapshot>(
        name: 'practice.open',
        validate: (_) => const [],
        execute: (_) async => ActionSuccess(await _snapshot()),
      ),
    );
    registry.register(
      AppAction<PracticeSubmission, bool>(
        name: 'practice.answer',
        validate: (p) => valid(p) ? const [] : invalid,
        execute: _answer,
      ),
    );
    registry.register(
      AppAction<List<PracticeSubmission>, List<bool>>(
        name: 'practice.submit_round',
        validate: (inputs) =>
            inputs.every(valid) &&
                inputs.map((p) => p.id).toSet().length == inputs.length
            ? const []
            : invalid,
        execute: _submitRound,
      ),
    );
    // Mantém o formato das tentativas de treino e o mesmo ID nos reenvios.
    registry.register(
      AppAction<PracticeSubmission, bool>(
        name: 'practice.room_guess',
        validate: (p) =>
            p.mode == 'sala' &&
                p.questionId.isNotEmpty &&
                Uuid.isValidUUID(fromString: p.id)
            ? const []
            : invalid,
        execute: (input) => _answer(input, guessed: true),
      ),
    );
    registry.register(
      AppAction<BookmarkChange, bool>(
        name: 'practice.bookmark',
        validate: (p) => p.questionId.isEmpty ? invalid : const [],
        execute: (p) => db.transaction(() async {
          final changedAt = clock();
          final changed =
              await (db.update(db.practiceQuestions)..where(
                    (q) => q.id.equals(p.questionId) & q.deletedAt.isNull(),
                  ))
                  .write(
                    PracticeQuestionsCompanion(
                      bookmarked: Value(p.enabled),
                      updatedAt: Value(changedAt),
                    ),
                  );
          if (changed != 1) {
            return const ActionFailure(
              RuleError(code: 'missing', message: 'Questão indisponível.'),
            );
          }
          await db.recordBookmarkEdit(p.questionId, changedAt);
          return ActionSuccess(p.enabled);
        }),
      ),
    );
  }
}

extension AttemptOutcome on PracticeAttempt {
  /// Acerto que conta como domínio: no chute, a questão volta para revisão.
  bool get mastered => expected == selected && !guessed;
}

class PracticeSnapshot {
  PracticeSnapshot(this.questions, this.attempts) {
    for (final a in attempts) {
      latest.putIfAbsent(a.questionId, () => a);
    }
  }
  final List<PracticeQuestion> questions;
  final List<PracticeAttempt> attempts;
  final latest = <String, PracticeAttempt>{};
  late final byId = {for (final q in questions) q.id: q};
  bool missed(String id) {
    final a = latest[id];
    return a != null && !a.mastered;
  }
}
