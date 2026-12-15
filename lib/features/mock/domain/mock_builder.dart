import 'dart:convert';
import 'dart:math' show max, min;

import '../../catalog/domain/exam_catalog.dart';
import '../../goal/domain/goal.dart';
import '../../questions/data/practice_store.dart';
import 'mock_exam.dart';

const _minutesPerQuestion = 3;
const _weakQuestions = 20;
const _weakSubjects = 3;
const _unknownSplit = 'Simulado geral: divisão estimada, sem dados do edital';
const _estimatedSplit =
    'Divisão por matéria estimada: o edital não informa quantas questões '
    'de cada uma.';

// Uma matéria do objetivo dentro de um bloco, com a quantidade exata (ainda
// fracionária) que ela tem na prova inteira.
typedef _Unit = ({String key, int block, double exact});
typedef _Plan = ({List<MockBlock> blocks, List<_Unit> units, List<int> sizes});

String _bare(String id) => id.startsWith('catalog:') ? id.substring(8) : id;

/// Monta um simulado do app com as questões do aparelho. A mesma [seed] gera a
/// mesma prova. Devolve nulo quando não há nenhuma questão das matérias.
///
/// [subjects] liga a matéria do objetivo às do banco (`bankSubjects`).
/// [minutes] é o tempo disponível; nulo usa a duração do tipo.
MockDraft? buildMock({
  required MockKind kind,
  required Goal goal,
  required Map<String, List<String>> subjects,
  required PracticeSnapshot bank,
  required ExamCatalog catalog,
  required int seed,
  int? minutes,
}) {
  if (kind == MockKind.real) {
    throw ArgumentError('A prova real vem de paperDraft.');
  }
  final exam = goal.catalogExamId == null
      ? null
      : catalog.exam(goal.catalogExamId!);
  final notices = <String>[];
  final keys = subjects.keys.where((k) => subjects[k]!.isNotEmpty).toList();

  _Plan plan;
  _Plan? examPlan;
  if (kind == MockKind.weak) {
    final weakest = _weakest(keys, subjects, bank);
    if (weakest.isEmpty) return null;
    final count = _clamp(_weakQuestions, minutes);
    plan = (
      blocks: const [MockBlock('Pontos fracos')],
      units: [
        for (final k in weakest)
          (key: k, block: 0, exact: count / weakest.length),
      ],
      sizes: [count],
    );
  } else {
    examPlan = _examPlan(exam, goal, subjects, keys, notices);
    plan = examPlan ?? _generalPlan(keys, notices);
  }
  if (plan.units.isEmpty) return null;

  final fullTotal = plan.units.fold<double>(0, (a, u) => a + u.exact).round();
  final official = goal.durationMinutes ?? exam?.durationMinutes;
  // Só parte das matérias da prova: o tempo acompanha, para manter o ritmo.
  final whole = examPlan == null
      ? fullTotal
      : exam!.blocks.fold<int>(0, (a, b) => a + b.questions);
  final partial = fullTotal < whole;
  final fullMinutes = official == null
      ? estimatedMinutes(fullTotal, essay: goal.essay ?? exam?.essay ?? false)
      : partial
      ? max(1, (official * fullTotal / whole).ceil())
      : official;
  if (partial && kind == MockKind.full) {
    notices.add(
      'Só com as matérias do seu objetivo: $fullTotal das $whole questões '
      'da prova',
    );
  }
  final int target;
  final int draftMinutes;
  switch (kind) {
    case MockKind.full:
      final limit = minutes == null || minutes >= fullMinutes
          ? fullMinutes
          : minutes;
      target = limit == fullMinutes
          ? fullTotal
          : max(1, (fullTotal * limit / fullMinutes).round());
      draftMinutes = limit;
    case MockKind.diagnostic || MockKind.mini:
      final base = kind == MockKind.mini ? 40 : 60;
      final limit = minutes == null || minutes > base ? base : minutes;
      target = max(1, limit ~/ _minutesPerQuestion);
      draftMinutes = limit;
    case MockKind.weak:
      target = plan.units.fold<double>(0, (a, u) => a + u.exact).round();
      draftMinutes = target * _minutesPerQuestion;
    case MockKind.real:
      return null;
  }

  final exactTotal = plan.units.fold<double>(0, (a, u) => a + u.exact);
  final wanted = _allocate([
    for (final u in plan.units) u.exact * target / exactTotal,
  ], target);

  final pool = _Pool(bank, goal.boardLabel, seed);
  final picked = <List<String>>[];
  final lack = <String, int>{};
  for (final (i, unit) in plan.units.indexed) {
    final ids = pool.take(subjects[unit.key]!, wanted[i]);
    picked.add(ids);
    if (ids.length < wanted[i]) {
      lack[unit.key] = (lack[unit.key] ?? 0) + wanted[i] - ids.length;
    }
  }
  if (picked.every((p) => p.isEmpty)) return null;

  String label(String key) =>
      catalog.subject(_bare(key))?.name ??
      goal.draftSubjects[key]?.name ??
      pool.label(subjects[key]!) ??
      key;
  for (final MapEntry(:key, :value) in lack.entries) {
    notices.add(
      value == 1
          ? 'Faltou 1 questão de ${label(key)}'
          : 'Faltaram $value questões de ${label(key)}',
    );
  }

  final blocks = <MockBlock>[];
  final items = <MockItem>[];
  for (final (b, block) in plan.blocks.indexed) {
    final before = items.length;
    for (final (i, unit) in plan.units.indexed) {
      if (unit.block != b) continue;
      for (final id in picked[i]) {
        items.add(
          MockItem(
            subjectKey: unit.key,
            block: blocks.length,
            questionId: id,
            expected: pool.answer(id),
          ),
        );
      }
    }
    final included = items.length - before;
    if (included == 0) continue;
    final minimum = block.minimum;
    blocks.add(
      MockBlock(
        block.name,
        minimum: minimum == null
            ? null
            : (minimum * included + plan.sizes[b] - 1) ~/ plan.sizes[b],
        points: block.points,
        weight: block.weight,
      ),
    );
  }

  if (kind == MockKind.full && (goal.essay ?? exam?.essay ?? false)) {
    notices.add('Na prova, este tempo também inclui a redação');
  }

  return MockDraft(
    kind: kind,
    title: '${kind.label} · ${goal.title}',
    // Prova menor por falta de questões mantém o ritmo, não o tempo todo.
    minutes: items.length >= target
        ? draftMinutes
        : max(1, (draftMinutes * items.length / target).ceil()),
    blocks: blocks,
    items: items,
    notices: notices,
    goalId: goal.id,
  );
}

/// Blocos do edital; nulo quando o catálogo não traz nada aproveitável.
_Plan? _examPlan(
  CatalogExam? exam,
  Goal goal,
  Map<String, List<String>> subjects,
  List<String> keys,
  List<String> notices,
) {
  if (exam == null || exam.blocks.isEmpty) return null;
  String? keyOf(String id) {
    for (final k in keys) {
      if (_bare(k) == id || subjects[k]!.any((s) => _bare(s) == id)) return k;
    }
    return null;
  }

  final blocks = <MockBlock>[];
  final sizes = <int>[];
  final units = <_Unit>[];
  var estimated = false;
  for (final block in exam.blocks) {
    final official = [for (final id in block.subjects) exam.questions[id]];
    final guessed = [
      for (final id in block.subjects)
        exam.questions[id] ?? exam.estimatedQuestions[id],
    ];
    final List<int?> weights;
    if (!official.contains(null)) {
      weights = official;
    } else if (!guessed.contains(null)) {
      weights = guessed;
      estimated = true;
    } else {
      weights = [for (final _ in block.subjects) 1];
      estimated = block.subjects.length > 1 || estimated;
    }
    final sum = weights.fold<int>(0, (a, b) => a + b!);
    final index = blocks.length;
    final exact = <String, double>{};
    for (final (i, id) in block.subjects.indexed) {
      final key = keyOf(id);
      if (key == null) continue;
      exact[key] = (exact[key] ?? 0) + block.questions * weights[i]! / sum;
    }
    if (exact.isEmpty) continue;
    blocks.add(
      MockBlock(
        block.name ?? 'Prova',
        minimum: block.minimumCorrect,
        points: block.pointsPerQuestion,
        weight: block.weight,
      ),
    );
    sizes.add(block.questions);
    for (final e in exact.entries) {
      units.add((key: e.key, block: index, exact: e.value));
    }
  }
  if (units.isEmpty) return null;
  if (estimated) notices.add(_estimatedSplit);
  return (blocks: blocks, units: units, sizes: sizes);
}

_Plan _generalPlan(List<String> keys, List<String> notices) {
  notices.add(_unknownSplit);
  return (
    blocks: const [MockBlock('Simulado geral')],
    units: [for (final k in keys) (key: k, block: 0, exact: 60 / keys.length)],
    sizes: const [60],
  );
}

int _clamp(int questions, int? minutes) => minutes == null
    ? questions
    : max(1, min(questions, minutes ~/ _minutesPerQuestion));

/// Maior resto, com ao menos 1 para cada matéria quando couber.
List<int> _allocate(List<double> exact, int target) {
  final n = exact.length;
  final floor = min(target, n);
  final counts = [
    for (final e in exact) max(target >= n ? 1 : 0, (e + 1e-9).floor()),
  ];
  var diff = target - counts.fold<int>(0, (a, b) => a + b);
  final byRemainder = List.generate(n, (i) => i)
    ..sort((a, b) {
      final ra = exact[a] - exact[a].floor(), rb = exact[b] - exact[b].floor();
      final c = rb.compareTo(ra);
      return c != 0 ? c : a.compareTo(b);
    });
  for (var i = 0; diff > 0; i++, diff--) {
    counts[byRemainder[i % n]]++;
  }
  // Sobra por causa do mínimo de 1: tira das maiores, de menor resto.
  for (var i = n - 1; diff < 0 && floor > 0; i = i == 0 ? n - 1 : i - 1) {
    final j = byRemainder[i];
    final minimum = target >= n ? 1 : 0;
    if (counts[j] > minimum) {
      counts[j]--;
      diff++;
    }
  }
  return counts;
}

/// Matérias com pior acerto; só conta quem já respondeu algo. `mastered`
/// é o único acerto: chute não prova domínio.
List<String> _weakest(
  List<String> keys,
  Map<String, List<String>> subjects,
  PracticeSnapshot bank,
) {
  final scored = <(String, double)>[];
  for (final k in keys) {
    final (right, total) = _record(subjects[k]!, bank);
    if (total == 0) continue;
    if (!bank.questions.any((q) => subjects[k]!.contains(q.subjectKey))) {
      continue;
    }
    scored.add((k, right / total));
  }
  scored.sort((a, b) {
    final rate = a.$2.compareTo(b.$2);
    return rate != 0 ? rate : a.$1.compareTo(b.$1);
  });
  return [for (final (k, _) in scored.take(_weakSubjects)) k];
}

(int, int) _record(List<String> ids, PracticeSnapshot bank) {
  final own = {
    for (final q in bank.questions)
      if (ids.contains(q.subjectKey)) q.id,
  };
  var right = 0, total = 0;
  for (final a in bank.attempts) {
    if (!own.contains(a.questionId)) continue;
    total++;
    if (a.mastered) right++;
  }
  return (right, total);
}

class _Pool {
  _Pool(this.bank, String board, this.seed) : _board = fold(board);
  final PracticeSnapshot bank;
  final int seed;
  final String _board;
  final _used = <String>{};
  final _payloads = <String, Map<String, dynamic>>{};

  Map<String, dynamic> _data(String id) => _payloads.putIfAbsent(
    id,
    () => jsonDecode(bank.byId[id]!.payload) as Map<String, dynamic>,
  );

  String answer(String id) => _data(id)['answer'] as String;

  String? label(List<String> ids) => bank.questions
      .where((q) => ids.contains(q.subjectKey))
      .map((q) => q.subjectLabel)
      .firstOrNull;

  List<String> take(List<String> subjectIds, int count) {
    final candidates = [
      for (final q in bank.questions)
        if (subjectIds.contains(q.subjectKey) && !_used.contains(q.id)) q.id,
    ]..sort();
    // Desempate pela seed: hash fixo do id, igual em qualquer execução.
    int rank(String id) => _mix(seed, id);
    int tier(String id) {
      final source = _data(id)['source'];
      return source is String && fold(source) == _board ? 0 : 1;
    }

    candidates.sort((a, b) {
      final ta = tier(a), tb = tier(b);
      if (ta != tb) return ta.compareTo(tb);
      final la = bank.latest[a]?.answeredMillis;
      final lb = bank.latest[b]?.answeredMillis;
      if ((la == null) != (lb == null)) return la == null ? -1 : 1;
      if (la != null && la != lb) return la.compareTo(lb!);
      return rank(a).compareTo(rank(b));
    });
    final chosen = candidates.take(count).toList();
    _used.addAll(chosen);
    // Mesmo texto de apoio fica junto, na posição da primeira questão dele.
    final groups = <String?, List<String>>{};
    final order = <Object>[];
    for (final id in chosen) {
      final passage = _data(id)['passage'];
      final key = passage is String && passage.trim().isNotEmpty
          ? passage
          : null;
      if (key == null) {
        order.add(id);
      } else {
        if (!groups.containsKey(key)) order.add(key);
        (groups[key] ??= []).add(id);
      }
    }
    return [
      for (final o in order)
        if (groups[o] case final g?) ...g else o as String,
    ];
  }
}

typedef MockAdvice = ({MockKind kind, String reason});

/// Tipo de simulado mais útil agora, com o motivo em uma frase.
MockAdvice suggestMock({
  required Goal goal,
  required Map<String, List<String>> subjects,
  required PracticeSnapshot bank,
  required List<MockSession> history,
  required DateTime today,
}) {
  if (history.isEmpty) {
    return (
      kind: MockKind.diagnostic,
      reason: 'Você ainda não fez nenhum simulado: comece pelo diagnóstico.',
    );
  }
  String? worst;
  var worstRate = 1.0, worstRight = 0, worstTotal = 0;
  for (final MapEntry(:key, value: ids) in subjects.entries) {
    final (right, total) = _record(ids, bank);
    if (total < 10) continue;
    final rate = right / total;
    if (rate < 0.5 && rate < worstRate) {
      worst = key;
      worstRate = rate;
      worstRight = right;
      worstTotal = total;
    }
  }
  if (worst != null) {
    final name =
        goal.draftSubjects[worst]?.name ??
        bank.questions
            .where((q) => subjects[worst]!.contains(q.subjectKey))
            .map((q) => q.subjectLabel)
            .firstOrNull ??
        worst;
    return (
      kind: MockKind.weak,
      reason:
          'Você acertou $worstRight de $worstTotal em '
          '$name: treine o ponto fraco.',
    );
  }
  final fulls = [
    for (final s in history)
      if (s.kind == MockKind.full && s.finished) s.finishedAt!,
  ]..sort();
  final sinceFull = fulls.isEmpty ? null : today.difference(fulls.last).inDays;
  final exam = goal.examDate;
  final daysToExam = exam?.difference(today).inDays;
  if ((sinceFull == null || sinceFull >= 14) &&
      (daysToExam == null || daysToExam > 7)) {
    return (
      kind: MockKind.full,
      reason: sinceFull == null
          ? 'Você ainda não fez um simulado completo.'
          : 'O último simulado completo foi há $sinceFull dias.',
    );
  }
  return (
    kind: MockKind.mini,
    reason: sinceFull == null
        ? 'A prova está próxima: um mini-simulado cabe na rotina.'
        : 'Seu último simulado completo foi há $sinceFull dias: faça um mini.',
  );
}

/// FNV-1a do id misturado com a seed, limitado a 32 bits.
int _mix(int seed, String id) {
  var h = 0x811c9dc5 ^ (seed & 0xffffffff);
  for (final unit in id.codeUnits) {
    h = ((h ^ unit) * 0x01000193) & 0xffffffff;
  }
  h ^= h >> 15;
  h = (h * 0x2c1b3c6d) & 0xffffffff;
  return h ^ (h >> 12);
}
