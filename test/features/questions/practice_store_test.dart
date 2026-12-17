import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/data/local_planning.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/questions/domain/practice_queue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final time = DateTime.utc(2026, 12, 13);
  ActionRegistry actions(AppDatabase db, {Future<Pack> Function()? load}) {
    final r = ActionRegistry();
    PracticeStore(db, () => time, load: load ?? bundledPractice).register(r);
    return r;
  }

  Future<PracticeSnapshot> open(ActionRegistry r) async {
    final result = await r.run('practice.open', true);
    if (result case ActionFailure(
      error: UnexpectedError(:final cause, :final stackTrace),
    )) {
      Error.throwWithStackTrace(cause, stackTrace);
    }
    return (result as ActionSuccess).value;
  }

  test('a entrega é atômica e pode ser repetida com os mesmos IDs', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final registry = actions(db);
    final questions = (await open(registry)).questions.take(2).toList();
    final answers = [
      for (final question in questions)
        (
          id: const Uuid().v4(),
          questionId: question.id,
          choice: (jsonDecode(question.payload) as Map)['answer'] as String,
          mode: 'practice',
        ),
    ];
    final last = answers.last;
    final broken = [
      answers.first,
      (id: last.id, questionId: last.questionId, choice: '', mode: last.mode),
    ];
    expect(
      await registry.run('practice.submit_round', broken),
      isA<ActionFailure>(),
    );
    expect((await open(registry)).attempts, isEmpty);
    for (var i = 0; i < 2; i++) {
      final result = await registry.run('practice.submit_round', answers);
      expect((result as ActionSuccess).value, [true, true]);
    }
    expect(
      (await open(registry)).attempts.map((attempt) => attempt.id),
      unorderedEquals(answers.map((answer) => answer.id)),
    );
  });

  test(
    'migra v3, instala tudo uma vez e conserva erros e favoritos após reabrir',
    () async {
      final temp = await Directory.systemTemp.createTemp('practice-');
      addTearDown(() => temp.delete(recursive: true));
      final file = File.fromUri(temp.uri.resolve('db.sqlite'));
      final old = AppDatabase(NativeDatabase(file));
      await old.saveSetting('onboarding', 'done');
      await old.customStatement('drop table mock_answers');
      await old.customStatement('drop table mock_exams');
      await old.customStatement('drop table practice_attempts');
      await old.customStatement('drop table practice_questions');
      await old.customStatement('pragma user_version=3');
      await old.close();
      final db = AppDatabase(NativeDatabase(file));
      final r = actions(db);
      final snap = await open(r);
      expect(await db.readSetting('onboarding'), 'done');
      final indexes = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='index' AND name='attempts_question'",
          )
          .get();
      expect(indexes, hasLength(1));
      expect(snap.questions, hasLength(4140));
      final catalog = await loadExamCatalog();
      const goal = Goal(
        exam: 'Piloto',
        levels: {
          'pt': SubjectLevel.easy,
          'ped': SubjectLevel.hard,
          'custom': SubjectLevel.never,
        },
      );
      final pool = localInventory(
        goal: goal,
        bank: snap,
        catalog: catalog,
        syllabus: const {
          'pt': ['Crase'],
        },
      );
      expect(pool['pt']!.topics[StudyActivity.questions], ['Crase']);
      expect(pool['pt']!.topics[StudyActivity.flashcards], ['Crase']);
      expect(pool['custom']!.topics[StudyActivity.questions], isEmpty);
      const imported = Goal(
        exam: 'Teste',
        source: GoalOrigin.edital,
        levels: {
          'a': SubjectLevel.easy,
          'b': SubjectLevel.medium,
          'c': SubjectLevel.never,
        },
      );
      final resolved = localInventory(
        goal: imported,
        bank: snap,
        catalog: catalog,
        customNames: const {
          'a': 'Língua Portuguesa',
          'b': 'Matemática e Raciocínio Lógico',
          'c': 'Noções de Informática',
        },
        syllabus: const {
          'a': ['interpretação de textos'],
          'b': ['porcentagem', 'lógica proposicional'],
          'c': ['tema sem equivalência'],
        },
      );
      expect(resolved['a']!.topics[StudyActivity.questions], [
        'Compreensão e interpretação de textos',
      ]);
      expect(
        resolved['b']!.contentKeys[(StudyActivity.questions, 'Porcentagem')],
        'mtm',
      );
      expect(
        resolved['b']!.contentKeys[(
          StudyActivity.questions,
          'Lógica proposicional',
        )],
        'mat',
      );
      expect(resolved['c']!.topics[StudyActivity.questions], isEmpty);
      final linked = generateStudyCalendar(
        startDate: time,
        goal: imported,
        inventory: resolved,
        profile: StudyProfile(dailyMinutes: List.filled(7, 120)),
      );
      final practice = linked.days
          .expand((day) => day.blocks)
          .where((b) => b.activity == StudyActivity.questions);
      expect(practice.map((b) => b.contentId), containsAll(['pt', 'mtm']));
      final targeted = localInventory(
        goal: goal,
        bank: snap,
        catalog: catalog,
        questionProfile: 'boa-viagem-2026/79',
      );
      expect(targeted['ped']!.topics[StudyActivity.questions], isNotEmpty);
      final calendar = generateStudyCalendar(
        startDate: time,
        goal: goal,
        inventory: pool,
        profile: StudyProfile(dailyMinutes: List.filled(7, 120)),
      );
      final blocks = calendar.days.expand((day) => day.blocks);
      // Português é habilidade: entra com questões, sem cartões.
      expect(
        blocks
            .where((b) => b.subjectKey == 'pt' && b.topic == 'Crase')
            .map((b) => b.activity)
            .toSet(),
        {StudyActivity.questions},
      );
      expect(
        blocks
            .where(
              (b) =>
                  b.activity == StudyActivity.questions &&
                  b.subjectKey == 'ped',
            )
            .map((b) => b.topic)
            .toSet()
            .length,
        greaterThan(1),
      );
      final picker = PracticeQueue(snap, 'practice', ['catalog:pt']);
      expect(picker.preferred, contains('pt'));
      expect(picker.match(PracticeFilter.coordination), hasLength(83));
      expect(picker.match(PracticeFilter.trueFalse), hasLength(72));
      expect(picker.match(PracticeFilter.multiple), hasLength(4068));
      final round = picker.start(
        picker.match(PracticeFilter.trueFalse),
        Random(123),
      );
      expect(round.map((x) => x.id).toSet(), hasLength(10));
      final q = round.first;
      final answer = picker.details(q)['answer'] as String;
      expect(
        await r.run('practice.bookmark', (questionId: q.id, enabled: true)),
        isA<ActionSuccess>(),
      );
      final data = (
        id: const Uuid().v4(),
        questionId: q.id,
        choice: answer == 'C' ? 'E' : 'C',
        mode: 'practice',
      );
      final results = await Future.wait([
        r.run('practice.answer', data),
        r.run('practice.answer', data),
      ]);
      expect(
        results.every((x) => x is ActionSuccess && x.value == false),
        isTrue,
      );
      expect(
        await r.run('practice.answer', (
          id: const Uuid().v4(),
          questionId: q.id,
          choice: 'B',
          mode: 'practice',
        )),
        isA<ActionFailure>(),
      );
      expect((await open(r)).attempts, hasLength(1));
      await db.close();
      final next = AppDatabase(NativeDatabase(file));
      addTearDown(next.close);
      final again = actions(next);
      final restored = await open(again);
      expect(restored.attempts, hasLength(1));
      final insights = localStudyInsights(
        bank: restored,
        activities: const [],
        referenceLocal: time.toLocal(),
      );
      expect(insights.summaries.single.scope.topic, q.topic);
      expect(insights.summaries.single.performance!.unsuccessful, 1);
      expect(insights.suggestions, isEmpty);
      expect(PracticeQueue(restored, 'favorites', []).rows.single.id, q.id);
      expect(PracticeQueue(restored, 'errors', []).rows.single.id, q.id);
      expect(
        PracticeQueue(
          restored,
          'practice',
          [],
        ).start(restored.questions, Random(0)).any((item) => item.id == q.id),
        isFalse,
      );
      await again.run('practice.answer', (
        id: const Uuid().v4(),
        questionId: q.id,
        choice: answer,
        mode: 'errors',
      ));
      final finalState = await open(again);
      expect(finalState.attempts, hasLength(2));
      expect(finalState.missed(q.id), isFalse);
      expect(finalState.questions, hasLength(4140));
    },
  );
  test(
    'pacote inválido não substitui dados nem perde favoritas na atualização',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final pack = await bundledPractice();
      final raw = jsonDecode(pack.files.first) as Map;
      raw['questoes'] = (raw['questoes'] as List).take(2).toList();
      Future<Pack> load() async =>
          (catalog: pack.catalog, files: [jsonEncode(raw)]);
      final r = actions(db, load: load);
      final snap = await open(r);
      final id = snap.questions.first.id;
      await r.run('practice.bookmark', (questionId: id, enabled: true));
      raw['questoes'].first['enunciado'] = 'Enunciado revisado';
      final updated = await open(actions(db, load: load));
      expect(updated.byId[id]!.bookmarked, isTrue);
      expect(updated.byId[id]!.payload, contains('Enunciado revisado'));
      raw['questoes'].first['gabarito'] = 'X';
      expect(
        await actions(db, load: load).run('practice.open', true),
        isA<ActionFailure>(),
      );
      expect((await open(r)).byId[id]!.bookmarked, isTrue);
    },
  );
}
