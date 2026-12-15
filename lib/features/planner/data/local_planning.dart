import 'dart:convert';

import '../../catalog/domain/exam_catalog.dart';
import '../../goal/data/catalog_seed.dart';
import '../../goal/domain/goal.dart';
import '../../mock/domain/mock_exam.dart';
import '../../questions/data/practice_store.dart';
import '../../study/domain/catalog.dart';
import '../domain/study_activity.dart';
import '../domain/study_calendar.dart';
import '../domain/study_insights.dart';

/// Leitura do histórico do treino. Uma resposta é uma observação, sem
/// duração inventada nem cópia do enunciado para o histórico de atividades.
StudyInsights localStudyInsights({
  required PracticeSnapshot bank,
  required Iterable<StudySession> activities,
  required DateTime referenceLocal,
}) {
  Iterable<StudySession> observations() sync* {
    yield* activities;
    for (final a in bank.attempts) {
      final q = bank.byId[a.questionId];
      if (q == null || q.deletedAt != null || a.deletedAt != null) continue;
      yield StudySession(
        id: 'answer/${a.id}',
        activity: StudyActivity.questions,
        startedAt: DateTime.fromMillisecondsSinceEpoch(a.answeredMillis),
        subjectKey: q.subjectKey,
        topic: q.topic,
        attempted: 1,
        successful: a.mastered ? 1 : 0,
      );
    }
  }

  return analyzeStudySessions(observations(), referenceLocal: referenceLocal);
}

/// O desempenho que pesa na alocação é o das últimas quatro semanas
/// praticadas de cada matéria.
const _performanceWindow = Duration(days: 28);

// Só vínculos explícitos ou equivalências de nome, nunca busca por fragmentos.
List<String> _catalogIds(String name, ExamCatalog catalog) {
  final normalized = fold(name).replaceFirst(RegExp(r'^nocoes de '), '');
  return switch (normalized) {
    'lingua portuguesa' => ['pt'],
    'matematica e raciocinio logico' ||
    'raciocinio logico e matematica' => ['mtm', 'mat'],
    _ => [
      for (final item in catalog.subjects)
        if (fold(item.name) == normalized) item.id,
    ],
  };
}

String _canonicalTopic(String text) {
  final t = fold(text);
  return switch (t) {
    'interpretacao de textos' ||
    'interpretacao de texto' => 'compreensao e interpretacao de textos',
    'ortografia' => 'ortografia oficial',
    'razao e proporcao' => 'razoes e proporcoes',
    'porcentagens' => 'porcentagem',
    'acentuacao' => 'acentuacao grafica',
    _ => t,
  };
}

/// Simulado montado na hora pelo app; o cronograma só guarda a duração.
const appMockId = 'app';

/// Abaixo disso nem o diagnóstico mais curto se sustenta.
const _minMockQuestions = 20;

/// Matéria do objetivo → matérias do banco de questões. Vazio sem vínculo.
Map<String, List<String>> bankSubjects(
  Goal goal,
  ExamCatalog catalog, {
  Map<String, String> customNames = const {},
  Map<String, String> subjectLinks = const {},
}) {
  final initial = [
    for (final (id, name, _) in catalogSeed) SubjectOption(id, name),
  ];
  final localIds = <String, String>{
    for (final subject in catalog.subjects)
      SubjectDraft(
        subject.name,
        const [],
        catalogId: subject.id,
      ).option(initial).id: subject.id,
  };
  return <String, List<String>>{
    for (final key in goal.levels.keys)
      key: switch (subjectLinks[key] ??
          goal.draftSubjects[key]?.catalogId ??
          localIds[key]) {
        final id? => [id],
        null => _catalogIds(
          customNames[key] ?? goal.draftSubjects[key]?.name ?? '',
          catalog,
        ),
      },
  };
}

Map<String, StudyInventory> localInventory({
  required Goal goal,
  required PracticeSnapshot bank,
  required ExamCatalog catalog,
  Map<String, List<String>> syllabus = const {},
  Map<String, num> weights = const {},
  Map<String, List<String>> manualReviews = const {},
  Map<String, String> customNames = const {},
  Map<String, String> subjectLinks = const {},
  String? questionProfile,
}) {
  final topics = <String, Set<String>>{};
  final errors = <String, Set<String>>{};
  for (final q in bank.questions) {
    if (q.deletedAt != null) continue;
    if (questionProfile != null) {
      final profiles = jsonDecode(q.payload)['profiles'] as Map?;
      if (profiles?[questionProfile] == null) continue;
    }
    (topics[q.subjectKey] ??= {}).add(q.topic);
    if (bank.missed(q.id)) (errors[q.subjectKey] ??= {}).add(q.topic);
  }
  final links = bankSubjects(
    goal,
    catalog,
    customNames: customNames,
    subjectLinks: subjectLinks,
  );
  final exam = goal.catalogExamId == null
      ? null
      : catalog.exam(goal.catalogExamId!);
  final grade = exam?.gradeShares;
  int? summed(Map<String, int>? counts, List<String> ids) {
    final found = [for (final id in ids) ?counts?[id]];
    return found.isEmpty ? null : found.fold<int>(0, (a, b) => a + b);
  }

  final shares = <String, double>{};
  for (final MapEntry(:key, value: ids) in links.entries) {
    final found = [for (final id in ids) ?grade?.subjects[id]];
    if (found.isNotEmpty) shares[key] = found.fold(0.0, (a, b) => a + b);
  }
  // Mínimo da matéria ou, sem ele, o do bloco em que ela cai; a proporção é
  // sobre as questões de onde o mínimo veio.
  (int?, double?) minimumOf(List<String> ids) {
    double? ratio(int minimum, int? questions) =>
        questions == null || questions == 0 ? null : minimum / questions;
    if (summed(exam?.minimums, ids) case final minimum?) {
      return (minimum, ratio(minimum, summed(exam?.questions, ids)));
    }
    for (final block in exam?.blocks ?? const <ExamBlock>[]) {
      final minimum = block.minimumCorrect;
      if (minimum != null && block.subjects.any(ids.contains)) {
        return (minimum, ratio(minimum, block.questions));
      }
    }
    return (null, null);
  }

  // Matéria sem número informado entra com a média das demais.
  final neutral = shares.isEmpty
      ? 1.0
      : shares.values.fold(0.0, (a, b) => a + b) / shares.length;

  // Bloco do edital em que a matéria cai.
  ExamPart? partOf(List<String> ids) {
    for (final (index, block)
        in (exam?.blocks ?? const <ExamBlock>[]).indexed) {
      if (!block.subjects.any(ids.contains)) continue;
      final minimum = block.minimumCorrect;
      return (
        name: block.name ?? 'Bloco ${index + 1}',
        questions: block.questions,
        share: grade == null
            ? null
            : block.subjects.fold<double>(
                0,
                (sum, id) => sum + (grade.subjects[id] ?? 0),
              ),
        minimum: minimum,
        ratio: minimum == null || block.questions == 0
            ? null
            : minimum / block.questions,
      );
    }
    return null;
  }

  final linked = links.values.expand((ids) => ids).toSet();
  final pool = bank.questions
      .where((q) => q.deletedAt == null && linked.contains(q.subjectKey))
      .length;
  final counted = exam == null
      ? 0
      : exam.blocks.isNotEmpty
      ? exam.blocks.fold<int>(0, (sum, b) => sum + b.questions)
      : exam.questions.values.fold<int>(0, (a, b) => a + b);
  final mocks = {
    if (pool >= _minMockQuestions)
      appMockId:
          goal.durationMinutes ??
          exam?.durationMinutes ??
          estimatedMinutes(
            counted == 0 ? 60 : counted,
            essay: goal.essay == true,
          ),
  };

  final result = <String, StudyInventory>{};
  for (final key in goal.levels.keys) {
    final draft = goal.draftSubjects[key];
    final ids = links[key]!;
    final id = ids.length == 1 ? ids.single : null;
    final outline = syllabus[key] ?? draft?.topics ?? const <String>[];
    final allowed = outline.map(_canonicalTopic).toSet();
    bool accepts(String value) =>
        allowed.isEmpty || allowed.contains(_canonicalTopic(value));
    final keys = <(StudyActivity, String?), String>{};
    final questions = <String>{}, reviews = <String>{}, cards = <String>{};
    final answered = <(int, bool, String)>[];
    final studied = <String>{};
    for (final attempt in bank.attempts) {
      final q = bank.byId[attempt.questionId];
      if (q == null ||
          q.deletedAt != null ||
          attempt.deletedAt != null ||
          !ids.contains(q.subjectKey) ||
          !accepts(q.topic)) {
        continue;
      }
      studied.add(q.topic);
      answered.add((attempt.answeredMillis, attempt.mastered, q.topic));
    }
    final since =
        answered.fold(0, (latest, a) => a.$1 > latest ? a.$1 : latest) -
        _performanceWindow.inMilliseconds;
    final recent = answered.where((a) => a.$1 >= since).toList();
    final results = <String, (int, int)>{};
    for (final (_, hit, topic) in recent) {
      final (tried, hits) = results[topic] ?? (0, 0);
      results[topic] = (tried + 1, hits + (hit ? 1 : 0));
    }
    final (minimum, ratio) = minimumOf(ids);
    final sources = [for (final id in ids) ?catalog.subject(id)];
    final name =
        customNames[key] ??
        draft?.name ??
        sources.map((s) => s.name).firstOrNull ??
        catalogSeed.where((s) => s.$1 == key).map((s) => s.$2).firstOrNull;
    // O tipo do catálogo vale; sem ele, o nome e os ids dão a pista.
    final declared = sources
        .map((s) => SubjectKind.values.asNameMap()[s.kind])
        .nonNulls
        .firstOrNull;
    final kind = declared ?? inferKind([?name, ...ids].join(' '));
    for (final source in ids) {
      for (final topic in (topics[source] ?? const <String>{}).where(accepts)) {
        questions.add(topic);
        keys.putIfAbsent((StudyActivity.questions, topic), () => source);
        if (errors[source]?.contains(topic) ?? false) {
          reviews.add(topic);
          keys.putIfAbsent((StudyActivity.review, topic), () => source);
        }
      }
      for (final item in entries('FLASH')) {
        final topic = item['topic'] as String;
        if (item['subject'] == source && accepts(topic)) {
          cards.add(topic);
          keys[(StudyActivity.flashcards, topic)] = source;
        }
      }
    }
    // Teoria é uma tarefa de leitura autônoma do programa, sem prometer aula.
    final reading = outline.isNotEmpty
        ? outline
        : catalog.subject(id ?? '')?.topics ?? const <String>[];
    result[key] = StudyInventory(
      weight: weights[key] ?? shares[key] ?? neutral,
      examShare: weights.containsKey(key) ? null : shares[key],
      shareEstimated: ids.any((id) => grade?.estimated.contains(id) ?? false),
      essayShare: goal.essay == true ? grade?.essay : null,
      studiedTopics: studied,
      minimumCorrect: minimum,
      minimumRatio: ratio,
      attempted: recent.length,
      correct: recent.where((a) => a.$2).length,
      contentKeys: keys,
      name: name,
      kind: kind,
      incidence: {
        for (final source in sources)
          for (final MapEntry(key: topic, value: level)
              in source.incidence.entries)
            topic: ?TopicIncidence.parse(level),
      },
      part: partOf(ids),
      topicResults: results,
      topics: {
        StudyActivity.theory: reading.isEmpty ? [null] : reading,
        StudyActivity.questions: questions.toList(),
        StudyActivity.flashcards: cards.toList(),
        StudyActivity.review: (manualReviews[key] ?? const <String>[])
            .where(accepts)
            .toList(),
        if (goal.essay == true)
          StudyActivity.essay: [
            for (final theme in entries('TEMAS')) theme['t'] as String,
          ],
      },
      spacedReviewTopics: reviews,
      mockExams: mocks,
    );
  }
  return Map.unmodifiable(result);
}
