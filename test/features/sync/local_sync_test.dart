import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/sync/data/local_sync_store.dart';
import 'package:efetivei/features/sync/domain/sync_controller.dart';
import 'package:efetivei/features/sync/domain/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();
final _question = _uuid.v4();
final _attempt = _uuid.v4();
final _start = DateTime.utc(2026, 12, 16);

class _Cloud {
  final files = <String, Map<String, Uint8List>>{};
  Map<String, Uint8List> of(String owner) => files.putIfAbsent(owner, () => {});

  void add(String owner, Uint8List bytes) =>
      of(owner)[SyncEngine.fileName(bytes)] = bytes;
}

class _Drive implements SyncDrive {
  _Drive(this.cloud);
  final _Cloud cloud;
  @override
  String? owner = 'google_a';
  @override
  bool get available => true;
  bool reverse = false;
  bool failBeforeWrite = false;
  bool loseAcknowledgment = false;
  Future<void> Function()? listed;
  int writes = 0;

  @override
  Future<void> authorize({required bool interactive}) async {}
  @override
  void clear() {}

  @override
  Future<List<SyncFile>> list(String owner) async {
    final keys = cloud.of(owner).keys.toList();
    await listed?.call();
    return [
      for (final name in reverse ? keys.reversed : keys) (id: name, name: name),
    ];
  }

  @override
  Future<Uint8List> read(String owner, SyncFile file) async =>
      cloud.of(owner)[file.id]!;

  @override
  Future<void> write(String owner, String name, Uint8List bytes) async {
    writes++;
    if (failBeforeWrite) throw const FormatException('queda durante o envio');
    cloud.of(owner)[name] = bytes;
    if (loseAcknowledgment) throw const FormatException('queda após o envio');
  }
}

class _Device {
  _Device(_Cloud cloud, {AnnulledContent? annulled}) {
    drive = _Drive(cloud)..owner = name;
    store = LocalSyncStore(
      db,
      () => clock,
      loadAnnulled: () async => annulled ?? {},
    );
    engine = SyncEngine(drive, store);
    addTearDown(db.close);
  }
  final name = 'google_a';
  final db = AppDatabase(NativeDatabase.memory());
  DateTime clock = _start;
  late final _Drive drive;
  late final LocalSyncStore store;
  late final SyncEngine engine;

  Future<void> run([void Function()? check]) => engine.run(
    drive.owner!,
    interactive: false,
    checkAccount: check ?? () {},
    afterMerge: () async {},
  );
  Future<void> seedQuestion({bool marked = false}) => db
      .into(db.practiceQuestions)
      .insert(
        PracticeQuestionsCompanion.insert(
          id: Value(_question),
          subjectKey: 'pt',
          subjectLabel: 'Português',
          topic: 'Banco local',
          payload: '{"prompt":"ENUNCIADO PRIVADO DO BANCO"}',
          bookmarked: Value(marked),
          createdAt: Value(_start),
          updatedAt: Value(_start),
        ),
      );
  Future<void> answer() => db
      .into(db.practiceAttempts)
      .insert(
        PracticeAttemptsCompanion.insert(
          id: Value(_attempt),
          questionId: _question,
          selected: 'A',
          expected: 'B',
          mode: 'sala',
          guessed: const Value(true),
          answeredMillis: _start.millisecondsSinceEpoch,
          updatedAt: Value(_start),
        ),
      );
  Future<void> goal(String exam) => db
      .into(db.goals)
      .insert(GoalsCompanion.insert(exam: exam, updatedAt: Value(clock)));
  Future<void> editGoal(String exam) =>
      (db.update(db.goals)..where((row) => row.active)).write(
        GoalsCompanion(exam: Value(exam), updatedAt: Value(clock)),
      );
  Future<String> activeExam() async =>
      (await (db.select(db.goals)..where((g) => g.active)).getSingle()).exam;
}

void main() {
  test('aparelhos convergem com os mesmos lotes em ordens opostas', () async {
    final cloud = _Cloud();
    final a = _Device(cloud), b = _Device(cloud);
    await a.goal('Objetivo A');
    b.clock = _start.add(const Duration(minutes: 1));
    await b.goal('Objetivo B');
    var listed = Completer<void>();
    var count = 0;
    Future<void> bothListed() {
      if (++count == 2) listed.complete();
      return listed.future;
    }

    a.drive.listed = bothListed;
    b.drive.listed = bothListed;
    await Future.wait([a.run(), b.run()]);
    expect(cloud.of(a.name), hasLength(2));
    a.drive.listed = null;
    b.drive.listed = null;
    b.drive.reverse = true;
    await b.run();
    await a.run();
    expect(await a.activeExam(), 'Objetivo B');
    expect(await b.activeExam(), 'Objetivo B');
    expect(await a.db.select(a.db.goals).get(), hasLength(2));
    expect(await b.db.select(b.db.goals).get(), hasLength(2));
    expect(cloud.of(a.name), hasLength(2));

    listed = Completer<void>();
    count = 0;
    a.clock = _start.add(const Duration(minutes: 2));
    b.clock = _start.add(const Duration(minutes: 3));
    await a.editGoal('Alteração concorrente A');
    await b.editGoal('Alteração concorrente B');
    a.drive.listed = bothListed;
    b.drive.listed = bothListed;
    await Future.wait([a.run(), b.run()]);
    a.drive.listed = null;
    b.drive.listed = null;
    await a.run();
    await b.run();
    expect(await a.activeExam(), 'Alteração concorrente B');
    expect(await b.activeExam(), 'Alteração concorrente B');
    expect(cloud.of(a.name), hasLength(4));
  });

  test('edição causal supera relógio adiantado e remoção viaja', () async {
    final cloud = _Cloud();
    final a = _Device(cloud), b = _Device(cloud);
    a.clock = _start.add(const Duration(days: 365));
    await a.goal('Adiantado');
    await a.seedQuestion(marked: true);
    await b.seedQuestion();
    await a.run();
    await b.run();
    expect(await b.activeExam(), 'Adiantado');
    expect(
      (await b.db.select(b.db.practiceQuestions).getSingle()).bookmarked,
      isTrue,
    );
    await b.editGoal('Edição posterior com relógio normal');
    await b.db
        .update(b.db.practiceQuestions)
        .write(const PracticeQuestionsCompanion(bookmarked: Value(false)));
    await b.run();
    await a.run();
    expect(await a.activeExam(), 'Edição posterior com relógio normal');
    expect(
      (await a.db.select(a.db.practiceQuestions).getSingle()).bookmarked,
      isFalse,
    );
    await b.run();
    expect(cloud.of(a.name), hasLength(2));
    await b.db
        .update(b.db.practiceQuestions)
        .write(const PracticeQuestionsCompanion(bookmarked: Value(true)));
    await b.db.recordBookmarkEdit(_question, b.clock);
    await b.run();
    await a.run();
    expect(
      (await a.db.select(a.db.practiceQuestions).getSingle()).bookmarked,
      isTrue,
    );
  });

  test(
    'plano e simulado voltam com a questão anulada do catálogo local',
    () async {
      const localContent = '{"prompt":"ENUNCIADO ANULADO DO CATÁLOGO"}';
      final cloud = _Cloud();
      final a = _Device(cloud);
      final b = _Device(cloud, annulled: {('prova-real', 0): localContent});
      final plan = 'planner.v1.${List.filled(64, 'a').join()}';
      await a.db.saveSetting(plan, '{"revision":1,"windows":[]}');
      final mock = await a.db
          .into(a.db.mockExams)
          .insertReturning(
            MockExamsCompanion.insert(
              kind: 'real',
              title: 'Simulado',
              sourceId: const Value('prova-real'),
              limitSeconds: 1800,
              payload: '{"notices":[],"blocks":[]}',
            ),
          );
      await a.db
          .into(a.db.mockAnswers)
          .insert(
            MockAnswersCompanion.insert(
              mockId: mock.id,
              position: 0,
              subjectKey: 'anulada',
              block: 0,
              content: const Value(localContent),
            ),
          );
      await a.run();
      expect(
        utf8.decode(cloud.of(a.name).values.single),
        isNot(contains('ENUNCIADO ANULADO')),
      );
      await b.run();
      expect(await b.db.readSetting(plan), '{"revision":1,"windows":[]}');
      final entry = await b.db.select(b.db.mockAnswers).getSingle();
      expect((entry.mockId, entry.content), (mock.id, localContent));
    },
  );

  test(
    'reenvio após queda antes e depois da publicação é idempotente',
    () async {
      final cloud = _Cloud();
      final a = _Device(cloud), b = _Device(cloud);
      await a.seedQuestion();
      await b.seedQuestion();
      await a.answer();
      a.drive.failBeforeWrite = true;
      await expectLater(a.run(), throwsFormatException);
      expect(cloud.of(a.name), isEmpty);
      a.drive.failBeforeWrite = false;
      a.drive.loseAcknowledgment = true;
      await expectLater(a.run(), throwsFormatException);
      expect(cloud.of(a.name), hasLength(1));
      a.drive.loseAcknowledgment = false;
      await a.run();
      await b.run();
      await b.run();
      expect(a.drive.writes, 2);
      expect(b.drive.writes, 0);
      final attempt = await b.db.select(b.db.practiceAttempts).getSingle();
      expect(
        (attempt.id, attempt.mode, attempt.guessed),
        (_attempt, 'sala', true),
      );
      expect(
        utf8.decode(cloud.of(a.name).values.single),
        isNot(contains('ENUNCIADO')),
      );
    },
  );

  test(
    'corrupção, versão futura e troca no commit preservam o banco',
    () async {
      final cloud = _Cloud();
      final a = _Device(cloud), b = _Device(cloud);
      await a.goal('Remoto');
      await a.run();
      final original = Map.of(cloud.of(a.name));
      cloud.of(a.name)['efetivei-sync-truncado.json'] = Uint8List.fromList([
        123,
      ]);
      Future<void> verify(SyncIssue issue) async {
        await expectLater(
          b.run(),
          throwsA(isA<SyncFailure>().having((e) => e.issue, 'issue', issue)),
        );
        expect(await b.db.select(b.db.goals).get(), isEmpty);
        expect(await b.db.select(b.db.preferences).get(), isEmpty);
        cloud.of(a.name)
          ..clear()
          ..addAll(original);
      }

      await verify(SyncIssue.corrupt);
      cloud.add(a.name, Uint8List.fromList(utf8.encode('{"schemaVersion":2}')));
      await verify(SyncIssue.newerVersion);

      var checks = 0;
      await expectLater(
        b.run(() {
          if (++checks == 5) throw const SyncFailure(SyncIssue.accountChanged);
        }),
        throwsA(isA<SyncFailure>()),
      );
      expect(await b.db.select(b.db.goals).get(), isEmpty);
      expect(await b.db.select(b.db.preferences).get(), isEmpty);
    },
  );

  test(
    'exige consentimento para trocar de conta e isola materiais por sub',
    () async {
      final cloud = _Cloud();
      final a = _Device(cloud);
      final controller = SyncController(
        a.engine,
        () => a.clock,
        beforeSync: () async {},
        afterMerge: () async {},
      );
      addTearDown(controller.dispose);
      await a.db.saveSetting('theme', 'dark');
      await a.db.saveSetting('practice.pack', 'interno');
      await a.db
          .into(a.db.studyMaterials)
          .insert(
            StudyMaterialsCompanion.insert(
              title: 'PDF do aparelho',
              size: 1,
              pdf: Value(Uint8List.fromList([1])),
            ),
          );
      final material = await a.db
          .into(a.db.studyMaterials)
          .insertReturning(
            StudyMaterialsCompanion.insert(
              title: 'Material da primeira conta',
              size: 2,
              driveId: const Value('drive_file_123'),
              ownerGoogleSub: Value(a.name),
            ),
          );
      await controller.load();
      await controller.automatic();
      expect(controller.enabled, isFalse);
      expect(cloud.files, isEmpty);
      expect(await controller.enable.run(a.name), isA<ActionSuccess<bool>>());
      final text = utf8.decode(cloud.of(a.name).values.single);
      expect(text, contains('Material da primeira conta'));
      expect(text, isNot(contains('PDF do aparelho')));
      expect(text, isNot(contains('practice.pack')));
      final sameOwner = _Device(cloud);
      await sameOwner.run();
      expect(
        (await sameOwner.db.select(sameOwner.db.studyMaterials).getSingle()).id,
        material.id,
      );
      await (a.db.delete(
        a.db.studyMaterials,
      )..where((t) => t.id.equals(material.id))).go();
      await controller.automatic();
      await sameOwner.run();
      expect(
        await sameOwner.db.select(sameOwner.db.studyMaterials).get(),
        isEmpty,
      );

      a.drive.owner = 'google_b';
      controller.identityChanged();
      await controller.automatic();
      expect(controller.accountChanged, isTrue);
      expect(cloud.files.containsKey('google_b'), isFalse);
      expect(
        await controller.synchronize.run(true),
        isA<ActionFailure<bool>>(),
      );
      expect(
        await controller.enable.run('google_b'),
        isA<ActionSuccess<bool>>(),
      );
      final switched = utf8.decode(cloud.of('google_b').values.single);
      expect(switched, contains('theme'));
      expect(switched, isNot(contains('drive_file_123')));
      expect(await controller.disable.run(true), isA<ActionSuccess<bool>>());
      expect((await a.store.settings()).enabled, isFalse);
    },
  );
}
