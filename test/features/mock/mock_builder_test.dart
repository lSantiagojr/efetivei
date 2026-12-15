import 'dart:convert';

import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/mock/domain/mock_builder.dart';
import 'package:efetivei/features/mock/domain/mock_exam.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime.utc(2026, 12, 15);

PracticeQuestion question(
  String id,
  String subject, {
  String source = 'CETREDE',
  String? passage,
}) => PracticeQuestion(
  id: id,
  createdAt: _day,
  updatedAt: _day,
  subjectKey: subject,
  subjectLabel: subject.toUpperCase(),
  topic: 't',
  bookmarked: false,
  payload: jsonEncode({
    'prompt': id,
    'passage': passage,
    'options': {'A': 'a', 'B': 'b'},
    'answer': 'B',
    'source': source,
  }),
);

PracticeAttempt attempt(
  String questionId, {
  bool right = true,
  bool guessed = false,
  int at = 1,
}) => PracticeAttempt(
  id: 'a-$questionId-$at',
  createdAt: _day,
  updatedAt: _day,
  questionId: questionId,
  selected: right ? 'B' : 'A',
  expected: 'B',
  mode: 'practice',
  answeredMillis: at,
  guessed: guessed,
);

List<PracticeQuestion> bankOf(Map<String, int> counts, {String? source}) => [
  for (final MapEntry(:key, :value) in counts.entries)
    for (var i = 0; i < value; i++)
      question('$key-$i', key, source: source ?? 'CETREDE'),
];

Goal goalOf(
  List<String> keys, {
  String? exam,
  String? board = 'CETREDE',
  int? minutes,
  DateTime? date,
  String? role,
}) => Goal(
  id: 'g1',
  exam: 'Prova',
  catalogExamId: exam,
  board: board,
  durationMinutes: minutes,
  examDate: date,
  role: role,
  levels: {for (final k in keys) k: SubjectLevel.medium},
);

Map<String, List<String>> linksOf(Iterable<String> keys) => {
  for (final k in keys) k: [k],
};

ExamCatalog catalogOf(List<CatalogExam> exams) =>
    ExamCatalog(version: 1, areas: const [], subjects: const [], exams: exams);

const _boaViagem = CatalogExam(
  id: 'bv',
  agency: 'Prefeitura',
  role: 'Psicopedagogo',
  area: 'educacao',
  subjects: ['pt', 'mtm', 'real', 'atu', 'ped', 'psicoped'],
  estimatedQuestions: {
    'pt': 13,
    'mtm': 10,
    'real': 3,
    'atu': 4,
    'ped': 10,
    'psicoped': 20,
  },
  blocks: [
    ExamBlock(
      name: 'Conhecimentos Gerais',
      subjects: ['pt', 'mtm', 'real', 'atu', 'ped'],
      questions: 40,
      pointsPerQuestion: 2.5,
      weight: 1,
      minimumCorrect: 20,
    ),
    ExamBlock(
      name: 'Conhecimentos Específicos',
      subjects: ['psicoped'],
      questions: 20,
      pointsPerQuestion: 5,
      weight: 3,
      minimumCorrect: 10,
    ),
  ],
  durationMinutes: 240,
);

const _bvKeys = ['pt', 'mtm', 'real', 'atu', 'ped', 'psicoped'];

MockDraft? build(
  MockKind kind, {
  List<PracticeQuestion>? questions,
  List<PracticeAttempt> attempts = const [],
  Goal? goal,
  Map<String, List<String>>? links,
  ExamCatalog? catalog,
  int seed = 1,
  int? minutes,
}) {
  final g = goal ?? goalOf(_bvKeys, exam: 'bv');
  return buildMock(
    kind: kind,
    goal: g,
    subjects: links ?? linksOf(g.levels.keys),
    bank: PracticeSnapshot(
      questions ?? bankOf({for (final k in _bvKeys) k: 80}),
      attempts,
    ),
    catalog: catalog ?? catalogOf([_boaViagem]),
    seed: seed,
    minutes: minutes,
  );
}

Map<String, int> bySubject(MockDraft d) {
  final out = <String, int>{};
  for (final i in d.items) {
    out[i.subjectKey] = (out[i.subjectKey] ?? 0) + 1;
  }
  return out;
}

void main() {
  group('divisão', () {
    test('Boa Viagem: 40 + 20 com divisão estimada e pesos do bloco', () {
      final d = build(MockKind.full)!;
      expect(d.items, hasLength(60));
      expect(bySubject(d), {
        'pt': 13,
        'mtm': 10,
        'real': 3,
        'atu': 4,
        'ped': 10,
        'psicoped': 20,
      });
      expect(d.blocks.map((b) => b.name), [
        'Conhecimentos Gerais',
        'Conhecimentos Específicos',
      ]);
      expect(d.items.where((i) => i.block == 0), hasLength(40));
      expect(d.items.where((i) => i.block == 1), hasLength(20));
      expect(d.blocks[0].minimum, 20);
      expect(d.blocks[1].minimum, 10);
      expect(d.blocks[1].points, 5);
      expect(d.blocks[1].weight, 3);
      expect(d.minutes, 240);
      expect(d.notices, hasLength(1));
      expect(d.notices.single, contains('estimada'));
      expect(d.kind, MockKind.full);
      expect(d.goalId, 'g1');
    });

    test('usa questions do edital e não avisa estimativa', () {
      const exam = CatalogExam(
        id: 'x',
        agency: 'A',
        role: 'R',
        area: 'a',
        subjects: ['pt', 'mtm'],
        questions: {'pt': 12, 'mtm': 8},
        estimatedQuestions: {'pt': 1, 'mtm': 99},
        blocks: [
          ExamBlock(
            subjects: ['pt', 'mtm'],
            questions: 20,
            pointsPerQuestion: 1,
            weight: 1,
          ),
        ],
      );
      final g = goalOf(['pt', 'mtm'], exam: 'x');
      final d = build(
        MockKind.full,
        goal: g,
        catalog: catalogOf([exam]),
        questions: bankOf({'pt': 30, 'mtm': 30}),
      )!;
      expect(bySubject(d), {'pt': 12, 'mtm': 8});
      expect(d.notices, isEmpty);
      expect(d.blocks.single.minimum, isNull);
    });

    test('sem dados do edital: divisão igual, um bloco e aviso', () {
      final g = goalOf(['pt', 'mtm', 'ped']);
      final d = build(
        MockKind.full,
        goal: g,
        questions: bankOf({'pt': 40, 'mtm': 40, 'ped': 40}),
      )!;
      expect(bySubject(d), {'pt': 20, 'mtm': 20, 'ped': 20});
      expect(d.blocks, hasLength(1));
      expect(
        d.notices,
        contains('Simulado geral: divisão estimada, sem dados do edital'),
      );
      expect(d.minutes, 180);
    });

    test('exame sem blocos cai no simulado geral', () {
      const bare = CatalogExam(
        id: 'b',
        agency: 'A',
        role: 'R',
        area: 'a',
        subjects: ['pt'],
      );
      final d = build(
        MockKind.full,
        goal: goalOf(['pt'], exam: 'b'),
        catalog: catalogOf([bare]),
        questions: bankOf({'pt': 70}),
      )!;
      expect(d.items, hasLength(60));
      expect(d.notices.single, startsWith('Simulado geral'));
    });
  });

  group('tamanho', () {
    test('mini: 40 min, 3 min por questão, proporcional ao edital', () {
      final d = build(MockKind.mini)!;
      expect(d.items, hasLength(13));
      expect(d.minutes, 40);
      // 13 questões do total de 60: psicoped 20/60*13 = 4,33
      expect(bySubject(d)['psicoped'], 4);
      expect(bySubject(d).keys, containsAll(_bvKeys));
      expect(bySubject(d).values.every((n) => n >= 1), isTrue);
    });

    test('diagnóstico: 60 min viram 20 questões', () {
      final d = build(MockKind.diagnostic)!;
      expect(d.items, hasLength(20));
      expect(d.minutes, 60);
    });

    test('minutes limita na mesma proporção e nunca amplia', () {
      expect(build(MockKind.mini, minutes: 15)!.items, hasLength(5));
      expect(build(MockKind.mini, minutes: 400)!.items, hasLength(13));
      final half = build(MockKind.full, minutes: 120)!;
      expect(half.items, hasLength(30));
      expect(half.minutes, 120);
    });

    test('arredonda pelo maior resto, somando exatamente o alvo', () {
      for (final m in [30, 33, 36, 39, 40]) {
        final d = build(MockKind.mini, minutes: m)!;
        expect(d.items, hasLength(m ~/ 3));
      }
    });

    test('poucas questões: ao menos 1 para quem couber', () {
      final d = build(MockKind.mini, minutes: 12)!;
      expect(d.items, hasLength(4));
      expect(bySubject(d)['psicoped'], isNotNull);
      expect(bySubject(d).values.every((n) => n >= 1), isTrue);
    });

    test('weak: 20 questões das 3 matérias com pior acerto', () {
      final attempts = [
        for (var i = 0; i < 10; i++) attempt('pt-$i', right: i < 8),
        for (var i = 0; i < 10; i++) attempt('mtm-$i', right: i < 2),
        for (var i = 0; i < 10; i++) attempt('real-$i', right: i < 5),
        // chute certo não é acerto
        for (var i = 0; i < 10; i++) attempt('atu-$i', guessed: true),
        for (var i = 0; i < 10; i++) attempt('ped-$i'),
      ];
      final d = build(MockKind.weak, attempts: attempts)!;
      expect(d.items, hasLength(20));
      expect(bySubject(d).keys.toSet(), {'atu', 'mtm', 'real'});
      expect(d.blocks, hasLength(1));
      expect(d.blocks.single.minimum, isNull);
      expect(d.minutes, 60);
    });

    test('weak sem nenhuma resposta não monta', () {
      expect(build(MockKind.weak), isNull);
    });

    test('full usa durationMinutes do objetivo antes do edital', () {
      final g = goalOf(_bvKeys, exam: 'bv', minutes: 200);
      expect(build(MockKind.full, goal: g)!.minutes, 200);
    });

    test('full só com parte das matérias mantém o ritmo da prova', () {
      final d = build(MockKind.full, goal: goalOf(['pt'], exam: 'bv'))!;
      expect(d.items.length, lessThan(60));
      expect(
        d.minutes,
        inInclusiveRange(d.items.length * 4 - 3, d.items.length * 4 + 3),
      );
      expect(d.notices.any((n) => n.contains('das 60 questões')), isTrue);
    });

    test('full cai em exam.durationMinutes e depois na estimativa', () {
      expect(build(MockKind.full)!.minutes, 240);
      const noTime = CatalogExam(
        id: 'n',
        agency: 'A',
        role: 'R',
        area: 'a',
        subjects: ['pt'],
        essay: true,
      );
      final d = build(
        MockKind.full,
        goal: goalOf(['pt'], exam: 'n'),
        catalog: catalogOf([noTime]),
        questions: bankOf({'pt': 70}),
      )!;
      expect(d.minutes, estimatedMinutes(60, essay: true));
    });
  });

  group('escolha', () {
    List<String> idsOf(MockDraft d) => [for (final i in d.items) i.questionId!];

    test('banca certa vem primeiro, sem diferenciar acento e caixa', () {
      final qs = [
        for (var i = 0; i < 10; i++) question('o$i', 'pt', source: 'FGV'),
        for (var i = 0; i < 5; i++) question('c$i', 'pt', source: 'cétredé'),
      ];
      final d = build(
        MockKind.full,
        goal: goalOf(['pt']),
        questions: qs,
        links: {
          'pt': ['pt'],
        },
        catalog: ExamCatalog.empty,
        minutes: 15,
      )!;
      expect(idsOf(d).take(5).every((id) => id.startsWith('c')), isTrue);
    });

    test('nunca respondida antes; depois a respondida há mais tempo', () {
      final qs = bankOf({'pt': 6});
      final attempts = [
        attempt('pt-0', at: 500),
        attempt('pt-1', at: 100),
        attempt('pt-2', at: 300),
        attempt('pt-3', at: 200),
      ];
      final d = build(
        MockKind.full,
        goal: goalOf(['pt']),
        questions: qs,
        links: {
          'pt': ['pt'],
        },
        catalog: ExamCatalog.empty,
        attempts: attempts,
        minutes: 12,
      )!;
      // 60 questões planejadas, 6 existentes: pede 60*12/180 = 4
      expect(d.items, hasLength(4));
      expect(idsOf(d).toSet(), {'pt-4', 'pt-5', 'pt-1', 'pt-3'});
    });

    test('mesma seed gera a mesma prova; outra seed pode mudar', () {
      final a = build(MockKind.full, seed: 7)!;
      final b = build(MockKind.full, seed: 7)!;
      expect(idsOf(a), idsOf(b));
      final c = build(MockKind.full, seed: 8)!;
      expect(idsOf(c), isNot(idsOf(a)));
    });

    test('sem repetir questões', () {
      final d = build(MockKind.full)!;
      expect(idsOf(d).toSet(), hasLength(60));
    });

    test('questões do mesmo texto ficam juntas', () {
      final qs = [
        for (var i = 0; i < 12; i++)
          question('p$i', 'pt', passage: i.isEven ? 'texto A' : 'texto B'),
        for (var i = 0; i < 12; i++) question('m$i', 'mtm'),
      ];
      final d = build(
        MockKind.full,
        goal: goalOf(['pt', 'mtm']),
        questions: qs,
        catalog: ExamCatalog.empty,
        minutes: 72,
      )!;
      final pt = [
        for (final i in d.items)
          if (i.subjectKey == 'pt') i.questionId!,
      ];
      final texts = [for (final id in pt) int.parse(id.substring(1)).isEven];
      var changes = 0;
      for (var i = 1; i < texts.length; i++) {
        if (texts[i] != texts[i - 1]) changes++;
      }
      expect(changes, lessThanOrEqualTo(1));
    });

    test('expected vem do payload da questão', () {
      expect(build(MockKind.mini)!.items.every((i) => i.expected == 'B'), true);
    });
  });

  group('falta de questões', () {
    test('prova menor e aviso, sem completar com outra matéria', () {
      final qs = bankOf({
        'pt': 80,
        'mtm': 80,
        'real': 80,
        'atu': 80,
        'ped': 80,
        'psicoped': 15,
      });
      final d = build(MockKind.full, questions: qs)!;
      expect(d.items, hasLength(55));
      expect(bySubject(d)['psicoped'], 15);
      expect(d.notices, contains('Faltaram 5 questões de PSICOPED'));
      // mínimo proporcional: ceil(10 * 15 / 20) = 8
      expect(d.blocks[1].minimum, 8);
    });

    test('matéria sem nenhuma questão some o bloco vazio', () {
      final qs = bankOf({
        'pt': 80,
        'mtm': 80,
        'real': 80,
        'atu': 80,
        'ped': 80,
      });
      final d = build(MockKind.full, questions: qs)!;
      expect(d.blocks, hasLength(1));
      expect(d.items.every((i) => i.block == 0), isTrue);
      expect(d.notices.any((n) => n.contains('psicoped')), isTrue);
    });

    test('sem nenhuma questão devolve nulo', () {
      expect(build(MockKind.full, questions: const []), isNull);
    });

    test('singular quando falta uma', () {
      final qs = bankOf({
        'pt': 80,
        'mtm': 80,
        'real': 80,
        'atu': 80,
        'ped': 80,
        'psicoped': 19,
      });
      expect(
        build(MockKind.full, questions: qs)!.notices,
        contains('Faltou 1 questão de PSICOPED'),
      );
    });
  });

  group('suggestMock', () {
    MockSession session(MockKind kind, DateTime finished) => MockSession(
      id: 's',
      kind: kind,
      title: 't',
      limitSeconds: 60,
      elapsedSeconds: 60,
      blocks: const [],
      entries: const [],
      startedAt: finished,
      finishedAt: finished,
    );

    MockAdvice advice({
      List<MockSession> history = const [],
      List<PracticeAttempt> attempts = const [],
      DateTime? date,
    }) => suggestMock(
      goal: goalOf(['pt', 'mtm'], date: date),
      subjects: linksOf(['pt', 'mtm']),
      bank: PracticeSnapshot(bankOf({'pt': 20, 'mtm': 20}), attempts),
      history: history,
      today: _day,
    );

    test('sem histórico: diagnóstico', () {
      expect(advice().kind, MockKind.diagnostic);
    });

    test('10+ respostas e menos de 50%: pontos fracos, citando o dado', () {
      final a = advice(
        history: [session(MockKind.mini, _day)],
        attempts: [
          for (var i = 0; i < 10; i++) attempt('mtm-$i', right: i < 4),
        ],
      );
      expect(a.kind, MockKind.weak);
      expect(a.reason, contains('4 de 10'));
    });

    test('9 respostas ou 50% exatos não disparam', () {
      expect(
        advice(
          history: [session(MockKind.mini, _day)],
          attempts: [
            for (var i = 0; i < 9; i++) attempt('mtm-$i', right: false),
            for (var i = 0; i < 10; i++) attempt('pt-$i', right: i < 5),
          ],
          date: _day.add(const Duration(days: 3)),
        ).kind,
        MockKind.mini,
      );
    });

    test('último full há 14+ dias e prova distante ou sem data: full', () {
      final old = [
        session(MockKind.full, _day.subtract(const Duration(days: 14))),
      ];
      final a = advice(history: old, date: _day.add(const Duration(days: 8)));
      expect(a.kind, MockKind.full);
      expect(a.reason, contains('14'));
      expect(advice(history: old).kind, MockKind.full);
    });

    test('nenhum full ainda e prova a mais de 7 dias: full', () {
      final h = [session(MockKind.mini, _day)];
      expect(
        advice(history: h, date: _day.add(const Duration(days: 30))).kind,
        MockKind.full,
      );
    });

    test('prova em 7 dias ou menos: mini', () {
      final h = [session(MockKind.mini, _day)];
      final a = advice(history: h, date: _day.add(const Duration(days: 7)));
      expect(a.kind, MockKind.mini);
    });

    test('full recente: mini', () {
      final h = [
        session(MockKind.full, _day.subtract(const Duration(days: 13))),
      ];
      expect(advice(history: h).kind, MockKind.mini);
    });
  });
}
