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
  ]) => {
    for (final (i, MapEntry(:key, value: subject)) in subjects.entries.indexed)
      key: StudyInventory(
        weight: subject.share ?? 1,
        examShare: subject.share,
        shareEstimated: estimated.contains(key),
        essayShare: essay ? essayShare : null,
        minimumCorrect: subject.minimum,
        minimumRatio: subject.ratio,
        attempted: answered[key]?.$1 ?? 0,
        correct: answered[key]?.$2 ?? 0,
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
        add(subject, block.topic == diagnosticTopic ? 8 : 12);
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
  List<StudyCalendar> weeks,
  List<StudyCalendarBlock> blocks,
  Map<DateTime, Map<String, StudyInventory>> inventories,

  /// Tempo de geração de cada semana.
  List<int> millis,
});

Run run(Persona persona) {
  final history = <StudyCalendarBlock>[];
  final weeks = <StudyCalendar>[];
  final inventories = <DateTime, Map<String, StudyInventory>>{};
  final millis = <int>[];
  var cursor = 0;
  var answered = <String, (int, int)>{};
  for (var w = 0; w < persona.weeks; w++) {
    final start = persona.start.add(Duration(days: 7 * w));
    final inventory = persona.inventory(answered);
    inventories[start] = inventory;
    final watch = Stopwatch()..start();
    final week = generateStudyCalendar(
      startDate: start,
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
    final blocks = [for (final day in week.days) ...day.blocks];
    history.addAll(blocks);
    weeks.add(week);
    if (persona.results) answered = simulate(persona, answered, blocks, w);
  }
  return (
    persona: persona,
    weeks: weeks,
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
    'Fundamentos da Psicopedagogia',
    'Construção do sujeito e da aprendizagem',
    'Desenvolvimento cognitivo, neurológico e psicomotor',
    'Piaget: Epistemologia Genética',
    'Linguagem e pensamento lógico-matemático',
    'Família, escola e aprendizagem',
    'Dificuldades e transtornos de aprendizagem',
    'Diagnóstico e intervenção psicopedagógica',
    'Psicopedagogia e inclusão',
    'Ética profissional',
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

const cetredeThemes = [
  'Inclusão escolar',
  'O papel da escola',
  'Avaliação formativa',
  'Família e escola',
  'Permanência escolar',
];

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
          'materias': ['pt', 'mat', 'atu', 'edu', 'did'],
          'questoes': 40,
          'pontosPorQuestao': 2.5,
          'peso': 1,
          'minimoAcertos': 20,
        },
        {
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
}) {
  final grade = cetredeExam.gradeShares;
  return Persona(
    name: name,
    start: start ?? DateTime.utc(2026, 12, 14),
    exam: cetredeExamDate,
    minutes: const [120, 120, 120, 120, 120, 240, 0],
    weeks: weeks,
    essayShare: grade.essay,
    themes: cetredeThemes,
    mockDuration: cetredeExam.durationMinutes,
    estimated: grade.estimated,
    results: results,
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
    b.topic != miniMockTopic;
bool isCorrection(StudyCalendarBlock b) =>
    b.activity == StudyActivity.review && b.subjectKey == wholeExamKey;
bool isRecall(StudyCalendarBlock b) =>
    !isCorrection(b) &&
    (b.activity == StudyActivity.review ||
        b.activity == StudyActivity.flashcards);

int sumMinutes(Iterable<StudyCalendarBlock> blocks) =>
    blocks.fold(0, (total, block) => total + block.minutes);

/// Plano legível para inspeção.
void writePlan(String path, String title, Run run) {
  final blocks = run.blocks;
  final exam = run.persona.exam;
  final out = StringBuffer('# $title\n\n## Resumo\n');
  final bySubject = <String, int>{}, byActivity = <String, int>{};
  for (final b in blocks) {
    final subject = isCorrection(b)
        ? 'Correção de simulado'
        : b.activity == StudyActivity.mockExam
        ? 'Simulado'
        : b.activity == StudyActivity.essay
        ? 'Redação'
        : cetredeNames[b.subjectKey]!;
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
    ..writeln('- Simulados completos: ${dates(isFullMock)}')
    ..writeln(
      '- Correções: ${dates((b) => isCorrection(b) && b.topic == null)}',
    )
    ..writeln('- Refações: ${dates((b) => b.topic == mockRetryTopic)}')
    ..writeln(
      '- Redações: ${dates((b) => b.activity == StudyActivity.essay, topic: true)}',
    );
  final audit = auditRun(run);
  out.writeln(
    '- Nota do avaliador: ${audit.score.toStringAsFixed(1)} '
    '(${audit.parts.entries.map((e) => '${e.key.name} ${e.value.round()}').join(', ')}); '
    'violações: ${audit.violations.length}',
  );
  for (final (w, week) in run.weeks.indexed) {
    out.writeln('\n## Semana ${w + 1}');
    for (final day in week.days) {
      if (exam != null && day.date.isAfter(exam)) continue;
      final label = dayLabel(day.date);
      if (day.blocks.isEmpty) {
        out.writeln('- $label: (sem estudo)');
      }
      for (final b in day.blocks) {
        out.writeln(
          '- $label · ${b.minutes} min · ${cetredeNames[b.subjectKey]} · '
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
