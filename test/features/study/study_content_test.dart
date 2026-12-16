import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/catalog/data/catalog_asset.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/study/data/study_content.dart';
import 'package:efetivei/features/study/domain/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cartões e temas entram uma vez e batem com o catálogo', () async {
    await loadStudyContent();
    final cards = entries('FLASH').length, themes = entries('TEMAS').length;
    await loadStudyContent();
    expect(entries('FLASH'), hasLength(cards));
    expect(entries('TEMAS'), hasLength(themes));
    expect(cards, greaterThan(150));
    expect(themes, 11);

    final exams = await loadExamCatalog();
    for (final card in entries('FLASH').where((c) => c['fonte'] != null)) {
      expect(
        exams.subject(card['subject'] as String)?.topics,
        contains(card['topic']),
        reason: card['f'] as String,
      );
    }
    for (final theme in entries('TEMAS')) {
      for (final text in theme['tx'] as List) {
        expect((text['p'] as String).length, greaterThan(60));
      }
    }
  });

  test('os três cargos de Boa Viagem têm questões para toda a prova', () async {
    final exams = await loadExamCatalog();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final registry = ActionRegistry();
    PracticeStore(db, () => DateTime.utc(2026, 12, 15)).register(registry);
    final bank =
        (await registry.run('practice.open', true) as ActionSuccess).value
            as PracticeSnapshot;
    int count(String id) =>
        bank.questions.where((q) => q.subjectKey == id).length;

    for (final (role, essay) in const [
      ('psicopedagogo', true),
      ('professor-pedagogia', true),
      ('agente-de-transito', false),
    ]) {
      final exam = exams.exam('prefeitura-boa-viagem-$role')!;
      expect(exam.essay, essay);
      expect(exam.durationMinutes, 240);
      expect(exam.blocks.map((b) => b.questions), [40, 20]);
      final shares = exam.gradeShares;
      expect(
        shares.subjects.values.fold(shares.essay ?? 0.0, (a, b) => a + b),
        closeTo(1, 1e-9),
      );
      for (final id in exam.subjects) {
        expect(
          count(id),
          greaterThanOrEqualTo(exam.estimatedQuestions[id]!),
          reason: '$role: $id',
        );
      }
    }
  });
}
