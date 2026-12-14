import 'dart:convert';

import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/data/local_planning.dart';
import 'package:efetivei/features/planner/domain/plan_edits.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/planner/domain/study_regime.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Segunda-feira.
final _monday = DateTime.utc(2026, 12, 14);

const _weights = {'pt': 30, 'mat': 25, 'inf': 20, 'dir': 15, 'rl': 10};
final _levels = {for (final key in _weights.keys) key: SubjectLevel.medium};

StudyInventory _source(int weight, {int? minimum, double? share}) =>
    StudyInventory(
      weight: weight,
      examShare: share,
      minimumCorrect: minimum,
      topics: {
        StudyActivity.theory: ['T1', 'T2', 'T3'],
        StudyActivity.questions: ['Q1', 'Q2', 'Q3'],
        StudyActivity.flashcards: ['T1', 'Q1'],
      },
      // Só depois de estudado um tópico pode ser revisado.
      spacedReviewTopics: ['T2', 'Q2'],
    );

final _inventory = {
  for (final entry in _weights.entries)
    entry.key: _source(entry.value, share: entry.value / 100),
};

StudyCalendar _week(
  List<int> minutes, {
  DateTime? exam,
  Map<String, SubjectLevel>? levels,
  Map<String, StudyInventory>? inventory,
  StudyStrategy strategy = const StudyStrategy(),
  Iterable<StudyCalendarBlock> history = const [],
  DateTime? start,
}) => generateStudyCalendar(
  startDate: start ?? _monday,
  goal: Goal(exam: 'Teste', levels: levels ?? _levels, examDate: exam),
  profile: StudyProfile(dailyMinutes: minutes, strategy: strategy),
  inventory: inventory ?? _inventory,
  history: history,
);

const _weekdaysOnly40 = [40, 40, 40, 40, 40, 0, 0];

Iterable<StudyCalendarBlock> _blocks(StudyCalendar week) =>
    week.days.expand((day) => day.blocks);

bool _isReview(StudyCalendarBlock b) =>
    b.activity == StudyActivity.review ||
    b.activity == StudyActivity.flashcards;

int _sum(Iterable<StudyCalendarBlock> blocks) =>
    blocks.fold(0, (total, block) => total + block.minutes);

/// Regras que valem para qualquer semana gerada.
void _checkShape(StudyCalendar week) {
  for (final day in week.days) {
    var end = 0;
    final perSubject = <String, int>{};
    final rules = dayRules(day.availableMinutes);
    expect(day.blocks.length, lessThanOrEqualTo(rules.activities));
    for (final block in day.blocks) {
      expect(block.startMinute, greaterThanOrEqualTo(end));
      end = block.endMinute;
      expect(end, lessThanOrEqualTo(day.availableMinutes));
      final (low, high) = switch (block.activity) {
        StudyActivity.strategy => (15, 20),
        // Caderno de erros e reforço são da prova toda.
        StudyActivity.review when block.subjectKey == wholeExamKey => (10, 60),
        StudyActivity.review || StudyActivity.flashcards => (10, 15),
        StudyActivity.questions => (20, 60),
        _ => (20, 45),
      };
      expect(
        block.minutes,
        inInclusiveRange(low, high),
        reason: '${day.date} ${block.subjectKey} ${block.activity}',
      );
      expect(block.minutes % 5, 0);
      expect(block.reason, isNotEmpty);
      perSubject.update(
        block.subjectKey,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
    }
    expect(perSubject.values, everyElement(lessThanOrEqualTo(120)));
    expect(_sum(day.blocks), lessThanOrEqualTo(360));
  }
}

void main() {
  test('40 min em dias úteis: poucas matérias por dia e revezamento', () {
    final week = _week(_weekdaysOnly40);
    _checkShape(week);
    final days = [
      for (final day in week.days.take(5))
        day.blocks.map((b) => b.subjectKey).toSet(),
    ];
    for (final subjects in days) {
      expect(subjects, hasLength(inInclusiveRange(1, 2)));
    }
    // A retomada do dia seguinte repete a matéria, mas nunca por três dias.
    for (var i = 2; i < days.length; i++) {
      expect(
        days[i - 2].intersection(days[i - 1]).intersection(days[i]),
        isEmpty,
      );
    }
    expect(days.expand((d) => d).toSet().length, greaterThanOrEqualTo(3));
    // A de maior peso abre a semana e volta no dia seguinte.
    expect(days[0], contains('pt'));
    expect(days[1], contains('pt'));
  });

  test('90 min por dia: duas matérias novas, no máximo três', () {
    final week = _week(List.filled(7, 90));
    _checkShape(week);
    for (final day in week.days) {
      expect(
        day.blocks.where((b) => !_isReview(b)).map((b) => b.subjectKey).toSet(),
        hasLength(inInclusiveRange(1, 2)),
      );
      expect(
        day.blocks.map((b) => b.subjectKey).toSet(),
        hasLength(inInclusiveRange(2, 3)),
      );
    }
  });

  test('6 h por dia: até cinco atividades, sem passar dos limites', () {
    final week = _week(List.filled(7, 360));
    _checkShape(week);
    for (final day in week.days) {
      final subjects = {
        for (final b in day.blocks)
          if (b.subjectKey != wholeExamKey) b.subjectKey,
      };
      expect(subjects.length, inInclusiveRange(3, _weights.length));
      expect(day.issues.map((i) => i.kind), isNot(contains(_cap)));
    }
  });

  test('24 h por dia: monta no máximo 6 h e avisa', () {
    final week = _week(List.filled(7, 1440));
    _checkShape(week);
    for (final day in week.days) {
      // Cinco atividades com duração por tipo; o que sobra vira folga.
      expect(_sum(day.blocks), inInclusiveRange(200, 360));
      final warning = day.issues.singleWhere((i) => i.kind == _cap);
      expect(warning.minutes, 1440 - 360);
    }
    expect(dailyCapMessage, contains('6 h'));
  });

  test('nenhuma matéria fica mais de sete dias sem aparecer', () {
    final levels = {..._levels, 'atu': SubjectLevel.easy};
    final inventory = {..._inventory, 'atu': _source(1)};
    StudyCalendarBlock past(String subject, int daysAgo) => StudyCalendarBlock(
      date: _monday.subtract(Duration(days: daysAgo)),
      startMinute: 0,
      minutes: 30,
      subjectKey: subject,
      activity: StudyActivity.questions,
    );
    StudyCalendar next(Iterable<StudyCalendarBlock> history) => _week(
      _weekdaysOnly40,
      levels: levels,
      inventory: inventory,
      history: history,
    );
    final fresh = next(const []);
    expect(_blocks(fresh).map((b) => b.subjectKey), isNot(contains('atu')));

    final late = next([
      past('atu', 8),
      for (final subject in _weights.keys) past(subject, 3),
    ]);
    expect(late.days.first.blocks.first.subjectKey, 'atu');

    // Semanas seguidas alcançam até a matéria de menor peso.
    final second = _week(
      _weekdaysOnly40,
      levels: levels,
      inventory: inventory,
      start: _monday.add(const Duration(days: 7)),
      history: _blocks(fresh),
    );
    // As retomadas dividem os dias: a matéria leve entra até a terceira semana.
    final third = _week(
      _weekdaysOnly40,
      levels: levels,
      inventory: inventory,
      start: _monday.add(const Duration(days: 14)),
      history: [..._blocks(fresh), ..._blocks(second)],
    );
    expect(
      [..._blocks(second), ..._blocks(third)].map((b) => b.subjectKey),
      contains('atu'),
    );
  });

  test('o domínio e o mínimo eliminatório mudam a frequência', () {
    int count(Map<String, StudyInventory> inventory, String subject) => _blocks(
      _week(
        List.filled(7, 40),
        levels: const {
          'a': SubjectLevel.medium,
          'b': SubjectLevel.medium,
          'c': SubjectLevel.medium,
          'd': SubjectLevel.medium,
        },
        inventory: inventory,
      ),
    ).where((b) => b.subjectKey == subject && !_isReview(b)).length;

    StudyInventory answered(int correct, {int weight = 10, int? minimum}) =>
        StudyInventory(
          weight: weight,
          minimumCorrect: minimum,
          attempted: 100,
          correct: correct,
          topics: {
            StudyActivity.questions: ['Q'],
          },
        );

    final byMastery = {
      'a': answered(20),
      'b': answered(95),
      'c': answered(55),
      'd': answered(55),
    };
    expect(count(byMastery, 'a'), greaterThan(count(byMastery, 'b')));
    final small = {
      'a': answered(55, weight: 40),
      'b': answered(55, weight: 40),
      'c': answered(55, weight: 15),
      'd': answered(30, weight: 5),
    };
    // O reforço é proporcional ao risco: longe do mínimo, a matéria volta mais.
    expect(
      count({...small, 'd': answered(30, weight: 5, minimum: 3)}, 'd'),
      greaterThanOrEqualTo(count(small, 'd')),
    );
  });

  test('reta final: menos teoria, mais revisão, nada novo na véspera', () {
    int theory(StudyCalendar week) =>
        _sum(_blocks(week).where((b) => b.activity == StudyActivity.theory));
    const beginner = {
      'pt': SubjectLevel.never,
      'mat': SubjectLevel.never,
      'inf': SubjectLevel.never,
      'dir': SubjectLevel.never,
      'rl': SubjectLevel.never,
    };
    final minutes = List.filled(7, 120);
    final early = _week(minutes, levels: beginner);
    final late = _week(
      minutes,
      levels: beginner,
      exam: _monday.add(const Duration(days: 10)),
    );
    _checkShape(late);
    // Quem nunca estudou ainda começa pela teoria, em blocos mais curtos.
    expect(theory(late), lessThan(theory(early)));
    expect(
      _sum(_blocks(late).where(_isReview)),
      greaterThanOrEqualTo(_sum(_blocks(early).where(_isReview))),
    );
    // Toda matéria com questões aparece, mesmo a de menor peso.
    expect(_blocks(late).map((b) => b.subjectKey), contains('rl'));

    final eve = _week(minutes, exam: _monday.add(const Duration(days: 2)));
    expect(_blocks(eve), isNotEmpty);
    expect(theory(eve), 0);
    // Sem leitura nova: o que não é revisão é treino com questões.
    final studying = _blocks(eve).where((b) => b.subjectKey != wholeExamKey);
    for (final block in studying.where((b) => !_isReview(b))) {
      expect(block.activity, StudyActivity.questions);
    }
  });

  test('o começo da preparação tem mais teoria que o meio', () {
    double share(SubjectLevel level) {
      final week = _week(
        List.filled(7, 120),
        levels: {for (final key in _levels.keys) key: level},
      );
      final main = _blocks(week).where((b) => !_isReview(b));
      return _sum(main.where((b) => b.activity == StudyActivity.theory)) /
          _sum(main);
    }

    expect(share(SubjectLevel.never), greaterThan(share(SubjectLevel.medium)));
  });

  test('o motivo traz o peso e o nível do aluno', () {
    final week = _week(
      _weekdaysOnly40,
      levels: {..._levels, 'pt': SubjectLevel.never},
    );
    // Português é habilidade: o motivo pede prática e traz o peso na nota.
    final first = week.days.first.blocks.firstWhere((b) => !_isReview(b));
    expect(first.subjectKey, 'pt');
    expect(first.reason, contains('prática com retorno'));
    expect(first.reason, contains('cerca de 30% da sua nota'));
  });

  test('o motivo é gravado e planos antigos continuam válidos', () {
    final plan = SavedPlan(
      goalId: 'g',
      routine: (
        profile: StudyProfile(dailyMinutes: _weekdaysOnly40),
        fixedWeekdays: const {},
        reviewOnly: false,
      ),
      startDate: _monday,
      blocks: _blocks(_week(_weekdaysOnly40)).toList(),
      nextCursor: 0,
    );
    final json = jsonDecode(jsonEncode(plan)) as Map<String, Object?>;
    final read = SavedPlan.fromJson(json);
    expect(read.blocks.first.reason, plan.blocks.first.reason);
    expect(
      completePlanBlock(read.blocks, (
        date: _monday,
        startMinute: 0,
      )).blocks.first.reason,
      plan.blocks.first.reason,
    );
    for (final block in json['blocks']! as List) {
      (block as Map).remove('reason');
    }
    expect(SavedPlan.fromJson(json).blocks.first.reason, isNull);
  });

  test('blocos do edital dão o peso na nota e o mínimo de cada matéria', () {
    ExamCatalog catalog({Object? essay, num points = 5}) =>
        ExamCatalog.fromJson({
          'materias': [
            {'id': 'pt', 'nome': 'Português'},
            {'id': 'mat', 'nome': 'Matemática'},
            {'id': 'esp', 'nome': 'Específica'},
          ],
          'concursos': [
            {
              'id': 'x',
              'orgao': 'Órgão',
              'cargo': 'Cargo',
              'area': 'a',
              'questoes': {'pt': 30, 'mat': 10},
              'redacao': essay,
              'blocos': [
                {
                  'materias': ['pt', 'mat'],
                  'questoes': 40,
                  'pontosPorQuestao': 2.5,
                  'peso': 1,
                  'minimoAcertos': 20,
                },
                {
                  'materias': ['esp'],
                  'questoes': 20,
                  'pontosPorQuestao': points,
                  'peso': 3,
                },
              ],
            },
          ],
        });

    final detailed = catalog(essay: {'peso': 1, 'pontos': 100});
    final exam = detailed.exam('x')!;
    expect(exam.essay, isTrue);
    // Com questões por matéria, a divisão do bloco não é estimativa.
    expect(exam.gradeShares.subjects, {
      'pt': closeTo(.15, 1e-9),
      'mat': closeTo(.05, 1e-9),
      'esp': closeTo(.6, 1e-9),
    });
    expect(exam.gradeShares.estimated, isEmpty);
    expect(exam.gradeShares.essay, closeTo(.2, 1e-9));

    final pool = localInventory(
      goal: const Goal(
        exam: 'Teste',
        catalogExamId: 'x',
        essay: true,
        levels: {'pt': SubjectLevel.medium, 'esp': SubjectLevel.medium},
      ),
      bank: PracticeSnapshot([], []),
      catalog: detailed,
    );
    expect(pool['pt']!.examShare, closeTo(.15, 1e-9));
    expect(pool['pt']!.minimumCorrect, 20);
    expect(pool['esp']!.weight, closeTo(.6, 1e-9));
    expect(pool['esp']!.essayShare, closeTo(.2, 1e-9));
    expect(pool['esp']!.shareEstimated, isFalse);

    // `redacao` continua aceitando só sim ou não.
    expect(catalog(essay: false).exam('x')!.essayScore, isNull);
    // Um bloco inválido descarta todos: volta a proporção simples, estimada.
    final broken = catalog(points: 0).exam('x')!;
    expect(broken.blocks, isEmpty);
    expect(broken.gradeShares.subjects, {'pt': .75, 'mat': .25});
    expect(broken.gradeShares.estimated, {'pt', 'mat'});
  });

  test('tópico errado no banco conta como já estudado', () {
    final week = _week(
      List.filled(7, 90),
      // Habilidade (Português) não usa revisão: o exemplo é de conceito.
      levels: const {'did': SubjectLevel.medium},
      inventory: {
        'did': StudyInventory(
          studiedTopics: const ['Crase'],
          spacedReviewTopics: const ['Crase', 'Concordância'],
          topics: const {
            StudyActivity.theory: ['Pontuação'],
            StudyActivity.questions: ['Crase', 'Concordância'],
          },
        ),
      },
    );
    // Crase já foi praticada: volta como retomada, não como tema novo.
    expect(
      week.days.first.blocks.singleWhere((b) => b.topic == 'Crase').reason,
      contains('retome'),
    );
  });

  test('pesos, mínimos e acertos vêm do concurso e do histórico', () {
    final catalog = ExamCatalog.fromJson({
      'areas': <Object>[],
      'materias': [
        {'id': 'pt', 'nome': 'Português'},
        {'id': 'inf', 'nome': 'Informática'},
        {'id': 'atu', 'nome': 'Atualidades'},
      ],
      'concursos': [
        {
          'id': 'x',
          'orgao': 'Órgão',
          'cargo': 'Cargo',
          'area': 'a',
          'materias': ['pt', 'inf', 'atu'],
          'questoes': {'pt': 30, 'inf': 10},
          'minimos': {'pt': 12},
        },
      ],
    });
    const levels = {
      'pt': SubjectLevel.medium,
      'inf': SubjectLevel.medium,
      'atu': SubjectLevel.medium,
    };
    Map<String, StudyInventory> pool(String? exam) => localInventory(
      goal: Goal(exam: 'Teste', catalogExamId: exam, levels: levels),
      bank: PracticeSnapshot([], []),
      catalog: catalog,
    );

    final weighted = pool('x');
    expect(weighted['pt']!.weight, .75);
    expect(weighted['pt']!.examShare, .75);
    expect(weighted['pt']!.minimumCorrect, 12);
    expect(weighted['inf']!.weight, .25);
    // Sem número no edital: peso médio e nenhuma porcentagem exibida.
    expect(weighted['atu']!.weight, .5);
    expect(weighted['atu']!.examShare, isNull);
    for (final source in pool(null).values) {
      expect(source.weight, 1);
      expect(source.examShare, isNull);
      expect(source.minimumCorrect, isNull);
    }
  });
}

const _cap = CalendarIssueKind.dailyCap;
