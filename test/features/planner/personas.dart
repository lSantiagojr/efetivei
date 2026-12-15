// Alunos sintéticos compartilhados pelos testes do gerador: cada um gera o
// horizonte inteiro, semana a semana, com histórico, como o app faz.
import 'dart:io';
import 'dart:math' show Random;

import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/plan_audit.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:efetivei/features/planner/domain/study_method.dart'
    show optionalPrefix;
import 'package:efetivei/features/planner/domain/study_regime.dart';

typedef Subject = ({
  String name,
  SubjectLevel level,
  List<String> topics,

  /// Parte na nota; nula quando o edital não informa.
  double? share,
  int? minimum,
  double? ratio,
});

final class Persona {
  Persona({
    required this.name,
    required this.start,
    required this.exam,
    required this.minutes,
    required this.subjects,
    required this.weeks,
    this.essay = true,
    this.essayShare,
    this.themes = const [],
    this.mockDuration,
    this.results = false,
    this.skill = const {},
    this.estimated = const {},
    this.strategy = const StudyStrategy(),
    this.pauses = const [],
    this.kinds = const {},
    this.incidence = const {},
    this.parts = const {},
    this.newsThemes = const {},
    this.diagnosis = const {},
    this.adaptive = false,
  });

  final String name;
  final DateTime start;
  final DateTime? exam;
  final List<int> minutes;
  final Map<String, Subject> subjects;
  final int weeks;
  final bool essay;
  final double? essayShare;
  final List<String> themes;

  /// Duração da prova completa; nula quando não há simulado no acervo.
  final int? mockDuration;

  /// Se o desempenho é registrado depois de cada semana.
  final bool results;

  /// Acerto de partida por matéria; o resto segue o nível declarado.
  final Map<String, double> skill;
  final Set<String> estimated;
  final StudyStrategy strategy;
  final List<DateTime> pauses;
  final Map<String, SubjectKind> kinds;
  final Map<String, Map<String, TopicIncidence>> incidence;
  final Map<String, ExamPart> parts;
  final Set<String> newsThemes;

  /// Resultado do diagnóstico, conhecido depois que ele acontece.
  final Map<String, SubjectAssessment> diagnosis;

  /// Refaz os próximos dias depois de cada simulado (na emergência, a cada
  /// dois dias), como pede o resultado novo.
  final bool adaptive;

  Goal get goal => Goal(
    exam: name,
    essay: essay,
    durationMinutes: mockDuration,
    examDate: exam,
    levels: {
      for (final MapEntry(:key, :value) in subjects.entries) key: value.level,
    },
  );

  StudyProfile get profile =>
      StudyProfile(dailyMinutes: minutes, strategy: strategy);

  Map<String, StudyInventory> inventory([
    Map<String, (int, int)> answered = const {},
    bool diagnosed = false,
  ]) => {
    for (final (i, MapEntry(:key, value: subject)) in subjects.entries.indexed)
      key: StudyInventory(
        weight: subject.share ?? 1,
        examShare: subject.share,
        shareEstimated: estimated.contains(key),
        essayShare: essay ? essayShare : null,
        minimumCorrect: subject.minimum,
        minimumRatio: subject.ratio,
        attempted:
            (answered[key]?.$1 ?? 0) +
            (diagnosed ? diagnosis[key]?.attempted ?? 0 : 0),
        correct:
            (answered[key]?.$2 ?? 0) +
            (diagnosed ? diagnosis[key]?.correct ?? 0 : 0),
        name: subject.name,
        kind: kinds[key],
        incidence: incidence[key] ?? const {},
        part: parts[key],
        assessment: diagnosed ? diagnosis[key] : null,
        newsThemes: newsThemes,
        topics: {
          StudyActivity.theory: subject.topics,
          StudyActivity.questions: subject.topics,
          StudyActivity.flashcards: subject.topics.take(3).toList(),
          if (essay) StudyActivity.essay: themes,
        },
        spacedReviewTopics: subject.topics.take(2).toList(),
        mockExams: i == 0 && mockDuration != null
            ? {'Simulado completo': mockDuration}
            : const {},
      ),
  };
}

double _rate(Persona persona, String subject) =>
    persona.skill[subject] ??
    switch (persona.subjects[subject]!.level) {
      SubjectLevel.never => 0.35,
      SubjectLevel.hard => 0.40,
      SubjectLevel.medium => 0.55,
      SubjectLevel.easy => 0.80,
    };

/// Desempenho de uma semana: determinístico, pelo nível de cada matéria.
Map<String, (int, int)> simulate(
  Persona persona,
  Map<String, (int, int)> answered,
  Iterable<StudyCalendarBlock> blocks,
  int week,
) {
  final result = {...answered};
  void add(String subject, int tried) {
    final (attempted, correct) = result[subject] ?? (0, 0);
    final rate = (_rate(persona, subject) + 0.02 * week).clamp(0.0, 0.95);
    result[subject] = (attempted + tried, correct + (tried * rate).round());
  }

  for (final block in blocks) {
    if (block.activity == StudyActivity.mockExam) {
      for (final subject in persona.subjects.keys) {
        if (block.topic == diagnosticTopic && persona.diagnosis.isNotEmpty) {
          continue;
        }
        final share = persona.parts[subject];
        final count = share == null || share.questions == null
            ? 8
            : share.questions! ~/
                  persona.parts.values
                      .where((part) => part.name == share.name)
                      .length;
        final duration = persona.mockDuration ?? block.minutes;
        add(subject, (count * block.minutes / duration).round());
      }
    } else if (block.activity == StudyActivity.questions &&
        persona.subjects.containsKey(block.subjectKey)) {
      add(block.subjectKey, block.minutes ~/ 5);
    }
  }
  return result;
}

typedef Run = ({
  Persona persona,
  List<({List<StudyCalendarDay> days})> weeks,
  List<StudyCalendarBlock> blocks,
  Map<DateTime, Map<String, StudyInventory>> inventories,

  /// Tempo de geração de cada semana.
  List<int> millis,
});

Run run(Persona persona) {
  final history = <StudyCalendarBlock>[];
  final days = <StudyCalendarDay>[];
  final inventories = <DateTime, Map<String, StudyInventory>>{};
  final millis = <int>[];
  var cursor = 0;
  var answered = <String, (int, int)>{};
  var start = persona.start;
  final end = persona.start.add(Duration(days: 7 * persona.weeks));
  final exam = persona.exam;
  final emergency =
      exam != null && exam.difference(persona.start).inDays <= emergencyDays;
  while (start.isBefore(end)) {
    final inventory = persona.inventory(
      answered,
      history.any((b) => b.topic == diagnosticTopic),
    );
    inventories[start] = inventory;
    final length = end.difference(start).inDays.clamp(1, 7);
    final watch = Stopwatch()..start();
    final week = generateStudyCalendar(
      startDate: start,
      days: length,
      goal: persona.goal,
      profile: persona.profile,
      inventory: inventory,
      cursor: cursor,
      history: history,
      pausedDates: persona.pauses,
      fixedWeekdays: persona.strategy.schedule == ScheduleMode.fixed
          ? {
              for (var day = 1; day <= 7; day++)
                day: persona.subjects.keys.toList(),
            }
          : const {},
    );
    millis.add(watch.elapsedMilliseconds);
    cursor = week.nextCursor;
    var kept = week.days;
    if (persona.adaptive) {
      for (var i = 0; i < week.days.length; i++) {
        final sat = week.days[i].blocks.any(
          (b) => b.activity == StudyActivity.mockExam,
        );
        if (sat || emergency && i == 1) {
          kept = week.days.sublist(0, i + 1);
          break;
        }
      }
    }
    final blocks = [for (final day in kept) ...day.blocks];
    history.addAll(blocks);
    days.addAll(kept);
    if (persona.results) {
      final week = start.difference(persona.start).inDays ~/ 7;
      answered = simulate(persona, answered, blocks, week);
    }
    start = start.add(Duration(days: kept.length));
  }
  return (
    persona: persona,
    weeks: [
      for (var i = 0; i < days.length; i += 7)
        (days: days.skip(i).take(7).toList()),
    ],
    blocks: history,
    inventories: inventories,
    millis: millis,
  );
}

PlanAudit auditRun(Run run) => auditPlan(
  days: [
    for (final week in run.weeks)
      for (final day in week.days)
        (date: day.date, available: day.availableMinutes, blocks: day.blocks),
  ],
  goal: run.persona.goal,
  profile: run.persona.profile,
  inventory: run.persona.inventory(),
  inventoryAt: (start) => run.inventories[start] ?? run.persona.inventory(),
);

// ----------------------------------------------------------------- CETREDE

/// Psicopedagogo, Prefeitura de Boa Viagem (CE), CETREDE, prova em 17/01/2027.
const cetredeNames = {
  'psico': 'Psicopedagogia (específica, peso 3)',
  'pt': 'Língua Portuguesa',
  'mat': 'Matemática',
  'atu': 'Atualidades e Convivência Societária',
  'edu': 'Conhecimentos Educacionais',
  'did': 'Didática',
  wholeExamKey: 'Prova toda',
};

const cetredeTopics = {
  'psico': [
    'Fundamentos e história da Psicopedagogia',
    psicoAssessment,
    psicoDisorders,
    psicoIntervention,
    'Piaget, Vygotsky e Wallon',
    'Família, escola e aprendizagem',
    'Inclusão e LBI (Lei 13.146/2015)',
    'Ética profissional (Código da ABPp)',
    'Desenvolvimento afetivo e relacional',
    'Atuação interdisciplinar',
    'Autores (Sara Paín, Alicia Fernández, Emília Ferreiro)',
  ],
  'pt': ['Interpretação de texto', 'Concordância', 'Crase', 'Pontuação'],
  'mat': ['Porcentagem', 'Razão e proporção', 'Regra de três', 'Problemas'],
  'atu': [
    'Atualidades do Ceará',
    'Política e sociedade',
    'História, geografia e economia de Boa Viagem',
    'Temas nacionais e internacionais',
  ],
  'edu': [
    'LDB',
    'BNCC',
    'ECA',
    'Educação inclusiva',
    'PNE',
    'Gestão democrática',
    'Paulo Freire',
  ],
  'did': [
    'Planejamento',
    'Avaliação da aprendizagem',
    'Libâneo',
    'Piaget, Vygotsky e Wallon',
  ],
};

const psicoAssessment =
    'Avaliação e diagnóstico psicopedagógico (EOCA, anamnese, provas '
    'operatórias)';
const psicoDisorders =
    'Dificuldades e transtornos de aprendizagem (dislexia, discalculia, TDAH, '
    'TEA, Lei 14.254/2021)';
const psicoIntervention = 'Intervenção psicopedagógica';

/// Incidência dos tópicos de Psicopedagogia; o resto é média.
const cetredeIncidence = {
  'psico': {
    psicoAssessment: TopicIncidence.high,
    psicoDisorders: TopicIncidence.high,
    psicoIntervention: TopicIncidence.high,
    'Fundamentos e história da Psicopedagogia': TopicIncidence.low,
    'Autores (Sara Paín, Alicia Fernández, Emília Ferreiro)':
        TopicIncidence.low,
  },
};

const cetredeThemes = [
  'Inclusão escolar',
  'Saúde mental dos jovens',
  'Avaliação formativa',
  'Desinformação nas redes',
  'Família e escola',
  'Mudanças climáticas e a vida nas cidades',
];

const cetredeNews = {
  'Saúde mental dos jovens',
  'Desinformação nas redes',
  'Mudanças climáticas e a vida nas cidades',
};

const cetredeDiagnosis = <String, SubjectAssessment>{
  'mat': (
    diagnostic: true,
    attempted: 4,
    correct: 1,
    topics: {'Porcentagem': (4, 1)},
  ),
  'psico': (
    diagnostic: true,
    attempted: 8,
    correct: 4,
    topics: {psicoIntervention: (4, 1), psicoAssessment: (4, 3)},
  ),
  'atu': (diagnostic: true, attempted: 3, correct: 1, topics: {}),
};

/// Edital: P1 com 40 questões de 2,5 pontos, P2 com 20 de 5 pontos e peso 3,
/// redação de 100 pontos. Nota = (P1 + 3·P2 + Redação) / 5.
final cetredeExam = ExamCatalog.fromJson({
  'concursos': [
    {
      'id': 'boa-viagem',
      'orgao': 'Prefeitura de Boa Viagem (CE)',
      'cargo': 'Psicopedagogo',
      'area': 'educacao',
      'blocos': [
        {
          'nome': 'Conhecimentos Gerais',
          'materias': ['pt', 'mat', 'atu', 'edu', 'did'],
          'questoes': 40,
          'pontosPorQuestao': 2.5,
          'peso': 1,
          'minimoAcertos': 20,
        },
        {
          'nome': 'Conhecimentos Específicos',
          'materias': ['psico'],
          'questoes': 20,
          'pontosPorQuestao': 5,
          'peso': 3,
          'minimoAcertos': 10,
        },
      ],
      'redacao': {'peso': 1, 'pontos': 100, 'minimo': 50},
      'duracaoMin': 240,
    },
  ],
}).exam('boa-viagem')!;

const cetredeLevels = {
  'psico': SubjectLevel.medium,
  'pt': SubjectLevel.easy,
  'mat': SubjectLevel.hard,
  'atu': SubjectLevel.never,
  'edu': SubjectLevel.medium,
  'did': SubjectLevel.medium,
};

final cetredeExamDate = DateTime.utc(2027, 1, 17);

Persona cetrede({
  String name = 'CETREDE (5 semanas)',
  DateTime? start,
  int weeks = 5,
  bool results = false,
  Map<String, double> skill = const {},
  bool diagnosed = false,
}) {
  final grade = cetredeExam.gradeShares;
  return Persona(
    incidence: cetredeIncidence,
    newsThemes: cetredeNews,
    diagnosis: diagnosed ? cetredeDiagnosis : const {},
    adaptive: diagnosed,
    kinds: const {
      'pt': SubjectKind.skill,
      'mat': SubjectKind.procedure,
      'atu': SubjectKind.news,
    },
    parts: {
      for (final block in cetredeExam.blocks)
        for (final id in block.subjects)
          id: (
            name: block.name!,
            questions: block.questions,
            share: block.subjects.fold<double>(
              0,
              (sum, id) => sum + grade.subjects[id]!,
            ),
            minimum: block.minimumCorrect,
            ratio: block.minimumCorrect! / block.questions,
          ),
    },
    name: name,
    start: start ?? DateTime.utc(2026, 12, 14),
    exam: cetredeExamDate,
    minutes: const [120, 120, 120, 120, 120, 240, 0],
    weeks: weeks,
    essayShare: grade.essay,
    themes: cetredeThemes,
    mockDuration: cetredeExam.durationMinutes,
    estimated: grade.estimated,
    results: results || diagnosed,
    skill: skill,
    subjects: {
      for (final MapEntry(:key, value: topics) in cetredeTopics.entries)
        key: (
          name: cetredeNames[key]!,
          level: cetredeLevels[key]!,
          topics: topics,
          share: grade.subjects[key],
          minimum: key == 'psico' ? 10 : 20,
          ratio: 0.5,
        ),
    },
  );
}

// ---------------------------------------------------------------- personas

List<String> _topics(String prefix, int count) => [
  for (var i = 1; i <= count; i++) '$prefix $i',
];

Map<String, Subject> _general({
  SubjectLevel Function(String)? level,
  int? minimum,
}) => {
  for (final (key, share, count) in [
    ('esp', 0.40, 14),
    ('pt', 0.20, 8),
    ('dir', 0.15, 10),
    ('mat', 0.15, 8),
    ('inf', 0.10, 6),
  ])
    key: (
      name: key,
      level:
          level?.call(key) ??
          switch (key) {
            'mat' => SubjectLevel.hard,
            'dir' => SubjectLevel.never,
            'inf' => SubjectLevel.easy,
            _ => SubjectLevel.medium,
          },
      topics: _topics(key, count),
      share: share,
      minimum: minimum,
      ratio: minimum == null ? null : 0.5,
    ),
};

final _themes = _topics('Tema', 30);
final _monday = DateTime.utc(2026, 12, 14);

/// Personas fixas do banco.
List<Persona> personas() => [
  cetrede(results: true),
  cetrede(name: 'CETREDE a 7 dias', start: DateTime.utc(2027, 1, 10), weeks: 1),
  cetrede(
    name: 'CETREDE a 14 dias',
    start: DateTime.utc(2027, 1, 3),
    weeks: 2,
    results: true,
  ),
  Persona(
    name: '3 meses, 1 h por dia',
    start: _monday,
    exam: _monday.add(const Duration(days: 91)),
    minutes: List.filled(7, 60),
    weeks: 13,
    themes: _themes,
    essayShare: 0.2,
    mockDuration: 180,
    results: true,
    subjects: _general(),
  ),
  Persona(
    name: '6 meses, 3 h por dia',
    start: _monday,
    exam: _monday.add(const Duration(days: 182)),
    minutes: const [180, 180, 180, 180, 180, 180, 0],
    weeks: 26,
    themes: _themes,
    essayShare: 0.2,
    mockDuration: 240,
    results: true,
    subjects: _general(),
  ),
  Persona(
    name: 'sem data de prova',
    start: _monday,
    exam: null,
    minutes: const [120, 120, 120, 120, 120, 180, 0],
    weeks: 10,
    themes: _themes,
    subjects: _general(),
  ),
  Persona(
    name: '45 min por dia',
    start: _monday,
    exam: _monday.add(const Duration(days: 56)),
    minutes: List.filled(7, 45),
    weeks: 8,
    themes: _themes,
    results: true,
    subjects: _general(minimum: 5),
  ),
  Persona(
    name: '6 h por dia',
    start: _monday,
    exam: _monday.add(const Duration(days: 42)),
    minutes: const [360, 360, 360, 360, 360, 360, 0],
    weeks: 6,
    themes: _themes,
    mockDuration: 240,
    results: true,
    subjects: _general(),
  ),
  Persona(
    name: 'sem redação',
    start: _monday,
    exam: _monday.add(const Duration(days: 35)),
    minutes: const [90, 90, 90, 90, 90, 180, 0],
    weeks: 5,
    essay: false,
    mockDuration: 180,
    results: true,
    subjects: _general(),
  ),
  Persona(
    name: 'forte em tudo',
    start: _monday,
    exam: _monday.add(const Duration(days: 42)),
    minutes: const [120, 120, 120, 120, 120, 120, 0],
    weeks: 6,
    themes: _themes,
    results: true,
    skill: const {'esp': 0.85, 'pt': 0.9, 'dir': 0.85, 'mat': 0.85, 'inf': 0.9},
    subjects: _general(level: (_) => SubjectLevel.easy),
  ),
  Persona(
    name: 'fraco em tudo, com mínimos',
    start: _monday,
    exam: _monday.add(const Duration(days: 56)),
    minutes: const [120, 120, 120, 120, 120, 180, 0],
    weeks: 8,
    themes: _themes,
    mockDuration: 240,
    results: true,
    skill: const {'esp': 0.3, 'pt': 0.35, 'dir': 0.25, 'mat': 0.2, 'inf': 0.35},
    subjects: _general(
      level: (key) =>
          key == 'mat' || key == 'dir' ? SubjectLevel.hard : SubjectLevel.never,
      minimum: 5,
    ),
  ),
];

/// Alunos aleatórios, sempre os mesmos para a mesma semente.
List<Persona> randomPersonas(int count, {int seed = 42}) {
  final random = Random(seed);
  int pick(List<int> values) => values[random.nextInt(values.length)];
  return [
    for (var n = 0; n < count; n++)
      () {
        final subjects = 1 + random.nextInt(8);
        final shares = [
          for (var i = 0; i < subjects; i++) 1 + random.nextInt(9),
        ];
        final total = shares.fold(0, (a, b) => a + b);
        final known = random.nextInt(4) > 0;
        final minimum = random.nextBool() ? 5 : null;
        final start = _monday.add(Duration(days: random.nextInt(7)));
        final left = random.nextInt(5) == 0
            ? null
            : random.nextInt(3) == 0
            ? 1 + random.nextInt(14)
            : 15 + random.nextInt(240);
        final base = pick([0, 15, 30, 45, 60, 90, 120, 180, 240, 360, 600]);
        final minutes = [
          for (var day = 0; day < 7; day++)
            random.nextInt(4) == 0
                ? pick([0, 0, 10, 25, 40, 90, 200, 1440])
                : base,
        ];
        return Persona(
          name: 'aleatória $n',
          start: start,
          exam: left == null ? null : start.add(Duration(days: left)),
          minutes: minutes,
          weeks: 1 + random.nextInt(3),
          essay: random.nextBool(),
          themes: _topics('Tema', random.nextInt(6)),
          essayShare: 0.2,
          mockDuration: random.nextBool() ? pick([60, 120, 240, 300]) : null,
          results: random.nextBool(),
          strategy: StudyStrategy(
            schedule: random.nextInt(8) == 0
                ? ScheduleMode.fixed
                : ScheduleMode.cycle,
            focus: StudyFocus.values[random.nextInt(8) % 3],
            interleave: random.nextBool(),
            spacedReview: random.nextInt(5) > 0,
          ),
          pauses: [
            if (random.nextInt(4) == 0)
              start.add(Duration(days: random.nextInt(7))),
          ],
          subjects: {
            for (var i = 0; i < subjects; i++)
              's$i': (
                name: 's$i',
                level: SubjectLevel.values[random.nextInt(4)],
                topics: _topics('s$i', random.nextInt(13)),
                share: known ? shares[i] / total : null,
                minimum: random.nextBool() ? minimum : null,
                ratio: null,
              ),
          },
        );
      }(),
  ];
}

// ------------------------------------------------------------------ leitura

String dayLabel(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

bool isFullMock(StudyCalendarBlock b) =>
    b.activity == StudyActivity.mockExam &&
    b.topic != diagnosticTopic &&
    b.topic != miniMockTopic &&
    b.topic != partialTopic;
bool isCorrection(StudyCalendarBlock b) =>
    b.activity == StudyActivity.review &&
    b.subjectKey == wholeExamKey &&
    (b.topic == null || b.topic == mockRetryTopic);
bool isRecall(StudyCalendarBlock b) =>
    b.subjectKey != wholeExamKey &&
    (b.activity == StudyActivity.review ||
        b.activity == StudyActivity.flashcards);

int sumMinutes(Iterable<StudyCalendarBlock> blocks) =>
    blocks.fold(0, (total, block) => total + block.minutes);

/// Plano legível para inspeção.
void writePlan(String path, String title, Run run) {
  final blocks = run.blocks
      .where((b) => !(b.reason?.startsWith(optionalPrefix) ?? false))
      .toList();
  final exam = run.persona.exam;
  final out = StringBuffer('# $title\n\n## Resumo\n');
  final bySubject = <String, int>{}, byActivity = <String, int>{};
  for (final b in blocks) {
    final subject = isCorrection(b)
        ? 'Correção de simulado'
        : b.activity == StudyActivity.mockExam
        ? 'Simulado'
        : switch (b.activity) {
            StudyActivity.essay ||
            StudyActivity.rubric ||
            StudyActivity.grading ||
            StudyActivity.rewrite => 'Redação',
            _ =>
              (run.persona.subjects[b.subjectKey]?.name ??
                  cetredeNames[b.subjectKey] ??
                  b.subjectKey),
          };
    bySubject[subject] = (bySubject[subject] ?? 0) + b.minutes;
    final activity = isCorrection(b) ? 'correction' : b.activity.name;
    byActivity[activity] = (byActivity[activity] ?? 0) + b.minutes;
  }
  final total = sumMinutes(blocks);
  final regular = sumMinutes(
    blocks.where(
      (b) => b.activity != StudyActivity.mockExam && !isCorrection(b),
    ),
  );
  final available = [
    for (final week in run.weeks)
      for (final day in week.days)
        if (exam == null || day.date.isBefore(exam)) day.availableMinutes,
  ].fold(0, (a, b) => a + b);
  final useful = run.weeks
      .expand((w) => w.days)
      .fold(
        0,
        (sum, d) =>
            sum +
            dayCapacity(
              d.date,
              d.availableMinutes,
              exam?.difference(d.date).inDays,
            ),
      );
  final optional = sumMinutes(run.blocks) - total;
  final direct = sumMinutes(blocks.where((b) => b.subjectKey != wholeExamKey));
  out.writeln(
    '- Capacidade útil: $useful min. Opcional fora da conta: $optional min. Estudo direto: $direct min.',
  );
  String percent(int value, int of) =>
      of == 0 ? '-' : '${(value * 100 / of).toStringAsFixed(1)}%';
  out.writeln(
    '- Total: $total min de $available disponíveis (${percent(total, available)}); '
    'regular: $regular min',
  );
  for (final entry in bySubject.entries) {
    out.writeln(
      '- ${entry.key}: ${entry.value} min '
      '(${percent(entry.value, total)} do total, '
      '${percent(entry.value, regular)} do regular)',
    );
  }
  for (final entry in byActivity.entries) {
    out.writeln(
      '- [${entry.key}]: ${entry.value} min (${percent(entry.value, total)})',
    );
  }
  String dates(bool Function(StudyCalendarBlock) test, {bool topic = false}) =>
      blocks
          .where(test)
          .map(
            (b) =>
                '${dayLabel(b.date)} (${b.minutes}'
                '${topic && b.topic != null ? ', ${b.topic}' : ''})',
          )
          .join(', ');
  out
    ..writeln('- Diagnóstico: ${dates((b) => b.topic == diagnosticTopic)}')
    ..writeln('- Mini-simulado: ${dates((b) => b.topic == miniMockTopic)}')
    ..writeln('- Parcial: ${dates((b) => b.topic == partialTopic)}')
    ..writeln('- Simulados completos: ${dates(isFullMock, topic: true)}')
    ..writeln(
      '- Correções: ${dates((b) => isCorrection(b) && b.topic == null)}',
    )
    ..writeln('- Refações: ${dates((b) => b.topic == mockRetryTopic)}')
    ..writeln(
      '- Redações: ${dates((b) => b.activity == StudyActivity.essay, topic: true)}',
    )
    ..writeln(
      '- Correções de redação: '
      '${dates((b) => b.activity == StudyActivity.grading)}',
    )
    ..writeln(
      '- Reescritas: ${dates((b) => b.activity == StudyActivity.rewrite)}',
    );
  final audit = auditRun(run);
  out.writeln(
    '- Nota do avaliador: ${audit.score.toStringAsFixed(1)} '
    '(${audit.parts.entries.map((e) => '${e.key.name} ${e.value.round()}').join(', ')}); '
    'violações: ${audit.violations.length}',
  );
  out.writeln('\n## Checagem final (R13)');
  for (final criterion in AuditCriterion.values) {
    final found = audit.gaps.where((gap) => gap.criterion == criterion);
    out.writeln(
      '- ${criterion.name}: '
      '${found.isEmpty ? 'ok' : found.map((g) => g.message).join(' ')}',
    );
  }
  for (final (w, week) in run.weeks.indexed) {
    out.writeln('\n## Semana ${w + 1}');
    for (final day in week.days) {
      if (exam != null && day.date.isAfter(exam)) continue;
      final label = dayLabel(day.date);
      if (day.blocks.isEmpty) {
        out.writeln(
          day.date == exam ? '- $label: prova' : '- $label: (sem estudo)',
        );
      }
      for (final b in day.blocks) {
        out.writeln(
          '- $label · ${b.minutes} min · ${(run.persona.subjects[b.subjectKey]?.name ?? cetredeNames[b.subjectKey] ?? b.subjectKey)} · '
          '${b.activity.name}${b.topic == null ? '' : ' (${b.topic})'} — '
          '${b.reason}',
        );
      }
      for (final issue in day.issues) {
        out.writeln(
          '  - aviso: ${issue.kind.name}'
          '${issue.topic == null ? '' : ' (${issue.topic})'}',
        );
      }
    }
  }
  Directory('build').createSync(recursive: true);
  File(path).writeAsStringSync(out.toString());
}
