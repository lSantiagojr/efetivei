// Regressão com um aluno real: Psicopedagogo, Prefeitura de Boa Viagem (CE),
// CETREDE, prova em 17/01/2027. Cinco semanas seguidas, como no app.
import 'dart:io';

import 'package:efetivei/features/catalog/domain/exam_catalog.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_method.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';
import 'package:flutter_test/flutter_test.dart';

const _names = {
  'psico': 'Psicopedagogia (específica, peso 3)',
  'pt': 'Língua Portuguesa',
  'mat': 'Matemática',
  'atu': 'Atualidades e Convivência Societária',
  'edu': 'Conhecimentos Educacionais',
  'did': 'Didática',
  wholeExamKey: 'Prova toda',
};

const _topics = {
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

const _themes = [
  'Inclusão escolar',
  'O papel da escola',
  'Avaliação formativa',
  'Família e escola',
  'Permanência escolar',
];

/// Edital: P1 com 40 questões de 2,5 pontos, P2 com 20 de 5 pontos e peso 3,
/// redação de 100 pontos. Nota = (P1 + 3·P2 + Redação) / 5.
final _exam = ExamCatalog.fromJson({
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

Map<String, StudyInventory> _inventory() {
  final grade = _exam.gradeShares;
  return {
    for (final MapEntry(:key, value: topics) in _topics.entries)
      key: StudyInventory(
        weight: grade.subjects[key]!,
        examShare: grade.subjects[key],
        shareEstimated: grade.estimated.contains(key),
        essayShare: grade.essay,
        minimumCorrect: _exam.blocks
            .firstWhere((block) => block.subjects.contains(key))
            .minimumCorrect,
        topics: {
          StudyActivity.theory: topics,
          StudyActivity.questions: topics,
          StudyActivity.flashcards: topics.take(3).toList(),
          StudyActivity.essay: _themes,
        },
        spacedReviewTopics: topics.take(2).toList(),
        mockExams: key == 'psico'
            ? const {'Simulado completo CETREDE': 240}
            : const {},
      ),
  };
}

const _levels = {
  'psico': SubjectLevel.medium,
  'pt': SubjectLevel.easy,
  'mat': SubjectLevel.hard,
  'atu': SubjectLevel.never,
  'edu': SubjectLevel.medium,
  'did': SubjectLevel.medium,
};

final _examDate = DateTime.utc(2027, 1, 17);

String _label(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

bool _isFullMock(StudyCalendarBlock b) =>
    b.activity == StudyActivity.mockExam && b.topic != diagnosticTopic;
bool _isCorrection(StudyCalendarBlock b) =>
    b.activity == StudyActivity.review && b.subjectKey == wholeExamKey;
bool _isRecall(StudyCalendarBlock b) =>
    !_isCorrection(b) &&
    (b.activity == StudyActivity.review ||
        b.activity == StudyActivity.flashcards);

int _sum(Iterable<StudyCalendarBlock> blocks) =>
    blocks.fold(0, (total, block) => total + block.minutes);

void main() {
  late final List<StudyCalendar> weeks;
  late final List<StudyCalendarDay> days;
  late final List<StudyCalendarBlock> blocks;

  setUpAll(() {
    final goal = Goal(
      exam: 'Prefeitura de Boa Viagem (CE) · Psicopedagogo · CETREDE',
      essay: true,
      durationMinutes: _exam.durationMinutes,
      examDate: _examDate,
      levels: _levels,
    );
    final inventory = _inventory();
    final profile = StudyProfile(
      dailyMinutes: const [120, 120, 120, 120, 120, 240, 0],
    );
    final history = <StudyCalendarBlock>[];
    var cursor = 0;
    weeks = [
      for (var w = 0; w < 5; w++)
        () {
          final week = generateStudyCalendar(
            startDate: DateTime.utc(2026, 12, 14 + 7 * w),
            goal: goal,
            profile: profile,
            inventory: inventory,
            cursor: cursor,
            history: history,
          );
          cursor = week.nextCursor;
          history.addAll(week.days.expand((day) => day.blocks));
          return week;
        }(),
    ];
    days = [for (final week in weeks) ...week.days];
    blocks = history;
    _write(weeks, blocks);
  });

  test('o peso na nota vem dos blocos do edital', () {
    final grade = _exam.gradeShares;
    expect(grade.subjects['psico'], closeTo(.6, 1e-9));
    expect(grade.subjects['pt'], closeTo(.04, 1e-9));
    expect(grade.essay, closeTo(.2, 1e-9));
    expect(grade.estimated, {'pt', 'mat', 'atu', 'edu', 'did'});
  });

  test('Psicopedagogia recebe a maior fatia do estudo regular', () {
    final regular = blocks.where(
      (b) => b.activity != StudyActivity.mockExam && !_isCorrection(b),
    );
    int of(String key) => _sum(regular.where((b) => b.subjectKey == key));
    expect(of('psico'), greaterThanOrEqualTo(_sum(regular) * .35));
    for (final key in _levels.keys.where((key) => key != 'psico')) {
      expect(of('psico'), greaterThan(of(key)), reason: key);
      expect(of(key), greaterThan(0), reason: key);
    }
  });

  test(
    'todos os tópicos de Psicopedagogia entram antes das últimas semanas',
    () {
      final seen = {
        for (final b in blocks)
          if (b.subjectKey == 'psico' &&
              b.date.isBefore(DateTime.utc(2027, 1, 4)))
            if (b.activity == StudyActivity.theory ||
                b.activity == StudyActivity.questions)
              b.topic,
      };
      expect(seen, containsAll(_topics['psico']!));
    },
  );

  test('uma redação por semana e a reescrita na semana seguinte', () {
    for (final (i, week) in weeks.indexed) {
      final essays = week.days
          .expand((day) => day.blocks)
          .where((b) => b.activity == StudyActivity.essay);
      final full = essays.where((b) => b.minutes >= 50);
      expect(full, hasLength(1), reason: 'semana ${i + 1}');
      expect(full.single.minutes, lessThanOrEqualTo(60));
      expect(
        essays.where((b) => b.minutes <= 30),
        hasLength(i == 0 ? 0 : 1),
        reason: 'reescrita da semana ${i + 1}',
      );
    }
  });

  test('simulados: poucos, longe da prova e sempre corrigidos', () {
    final full = blocks.where(_isFullMock).toList();
    expect(full, isNotEmpty);
    expect(full.length, lessThanOrEqualTo(3));
    expect(_sum(full), lessThanOrEqualTo(_sum(blocks) * .2));
    for (var i = 1; i < full.length; i++) {
      expect(
        full[i].date.difference(full[i - 1].date).inDays,
        greaterThanOrEqualTo(14),
      );
    }
    expect(
      _examDate.difference(full.last.date).inDays,
      inInclusiveRange(7, 10),
    );
    final diagnostic = blocks.where((b) => b.topic == diagnosticTopic).single;
    expect(diagnostic.minutes, inInclusiveRange(90, 120));
    expect(diagnostic.date.isBefore(DateTime.utc(2026, 12, 21)), isTrue);
    for (final mock in blocks.where(
      (b) => b.activity == StudyActivity.mockExam,
    )) {
      expect(mock.subjectKey, wholeExamKey);
      expect(_examDate.difference(mock.date).inDays, greaterThan(2));
      final next = days.firstWhere(
        (day) => day.date.isAfter(mock.date) && day.blocks.isNotEmpty,
      );
      final correction = next.blocks.where(_isCorrection).single;
      expect(correction.minutes, inInclusiveRange(30, 45));
      expect(
        correction.reason,
        'Corrigir o simulado: pontuar e separar erros e chutes',
      );
    }
  });

  test('revisão e cartões só depois do primeiro estudo do tópico', () {
    final studied = <(String, String?)>{};
    for (final day in days) {
      for (final b in day.blocks.where(_isRecall)) {
        expect(
          studied,
          contains((b.subjectKey, b.topic)),
          reason: '${_label(day.date)} ${b.subjectKey} ${b.topic}',
        );
      }
      for (final b in day.blocks) {
        if (b.activity == StudyActivity.theory ||
            b.activity == StudyActivity.questions) {
          studied.add((b.subjectKey, b.topic));
        }
      }
    }
    expect(blocks.where(_isRecall), isNotEmpty);
  });

  test('matéria difícil ou nova começa pela teoria', () {
    for (final key in ['mat', 'atu']) {
      final first = <String?, StudyActivity>{};
      for (final b in blocks.where((b) => b.subjectKey == key)) {
        first.putIfAbsent(b.topic, () => b.activity);
      }
      expect(first.values, everyElement(StudyActivity.theory), reason: key);
    }
  });

  test('durações em passos de 5 e poucas atividades por dia', () {
    for (final day in days) {
      expect(
        day.blocks.length,
        lessThanOrEqualTo(day.availableMinutes <= 120 ? 3 : 5),
        reason: _label(day.date),
      );
      for (final b in day.blocks) {
        final reason = '${_label(day.date)} ${b.subjectKey} ${b.activity}';
        expect(b.minutes % 5, 0, reason: reason);
        expect(b.reason, isNotEmpty, reason: reason);
        final range = switch (b.activity) {
          _ when _isCorrection(b) => (20, 45),
          StudyActivity.mockExam => (90, 240),
          StudyActivity.essay => (20, 60),
          StudyActivity.review || StudyActivity.flashcards => (10, 15),
          StudyActivity.questions => (25, 35),
          _ => (25, 60),
        };
        expect(b.minutes, inInclusiveRange(range.$1, range.$2), reason: reason);
      }
    }
  });

  bool studies(StudyCalendarBlock b) =>
      b.activity == StudyActivity.theory ||
      b.activity == StudyActivity.questions;
  bool active(StudyCalendarBlock b) =>
      b.subjectKey != wholeExamKey &&
      (b.activity == StudyActivity.questions || _isRecall(b));

  test('cada tópico novo é retomado de memória em 1 a 3 dias', () {
    final first = <(String, String?), DateTime>{};
    for (final b in blocks.where(studies)) {
      if (b.subjectKey == wholeExamKey) continue;
      first.putIfAbsent((b.subjectKey, b.topic), () => b.date);
    }
    for (final MapEntry(key: (subject, topic), value: date) in first.entries) {
      // Sem dia de estudo antes da prova não há onde retomar.
      if (!date.isBefore(_examDate.subtract(const Duration(days: 1)))) continue;
      expect(
        blocks.where(
          (b) =>
              active(b) &&
              b.subjectKey == subject &&
              b.topic == topic &&
              b.date.difference(date).inDays >= 1 &&
              b.date.difference(date).inDays <= 3,
        ),
        isNotEmpty,
        reason: '${_label(date)} $subject $topic',
      );
    }
  });

  test('matéria que decide a nota abre tudo antes da reta final', () {
    final from = _examDate.subtract(
      Duration(
        days: finalStretchFor(_examDate.difference(days.first.date).inDays),
      ),
    );
    final seen = {
      for (final b in blocks.where(studies))
        if (b.subjectKey == 'psico' && b.date.isBefore(from)) b.topic,
    };
    final warned = {
      for (final day in days)
        for (final issue in day.issues)
          if (issue.kind == CalendarIssueKind.uncoveredTopic) issue.topic,
    };
    for (final topic in _topics['psico']!) {
      expect(seen.contains(topic) || warned.contains(topic), isTrue);
    }
    // Na reta final ela vira treino sem consulta.
    final closing = blocks.where(
      (b) =>
          b.subjectKey == 'psico' &&
          !_isRecall(b) &&
          !b.date.isBefore(from) &&
          _examDate.difference(b.date).inDays > 2,
    );
    expect(closing, isNotEmpty);
    for (final b in closing) {
      expect(b.activity, StudyActivity.questions);
      expect(b.reason, contains('sem consulta e revisão da teoria dos erros'));
    }
  });

  test('a teoria de matéria difícil alterna exemplo e prática', () {
    final theory = blocks.where(
      (b) =>
          (b.subjectKey == 'mat' || b.subjectKey == 'atu') &&
          b.activity == StudyActivity.theory,
    );
    expect(theory, isNotEmpty);
    expect(
      theory.map((b) => b.reason),
      everyElement(startsWith(workedExampleReason)),
    );
  });

  test('redações rodam os temas e a última é inédita', () {
    final essays = blocks.where((b) => b.activity == StudyActivity.essay);
    final used = <String?>[];
    for (final essay in essays) {
      if (essay.minutes < 40) {
        expect(essay.topic, used.last, reason: 'reescrita usa o tema anterior');
        continue;
      }
      if (used.toSet().length < _themes.length) {
        expect(used, isNot(contains(essay.topic)), reason: _label(essay.date));
      }
      used.add(essay.topic);
    }
    expect(used.sublist(0, used.length - 1), isNot(contains(used.last)));
    expect(
      days.expand((day) => day.issues).map((i) => i.kind),
      isNot(contains(CalendarIssueKind.fewEssayThemes)),
    );
  });

  test('cada simulado completo é corrigido e depois refeito', () {
    for (final mock in blocks.where(_isFullMock)) {
      final next = days.firstWhere(
        (day) => day.date.isAfter(mock.date) && day.blocks.isNotEmpty,
      );
      final correction = next.blocks.where(_isCorrection).single;
      expect(correction.minutes, 45);
      final retry = blocks.where((b) {
        final after = b.date.difference(mock.date).inDays;
        return b.topic == mockRetryTopic && after >= 2 && after <= 4;
      }).single;
      expect(retry.date, isNot(next.date));
      expect(retry.minutes, inInclusiveRange(30, 45));
      expect(retry.reason, mockRetryReason);
    }
  });

  test('o tempo disponível é usado e segue o peso de cada matéria', () {
    final eve = _examDate.subtract(const Duration(days: 1));
    final counted = days.where((day) => day.date.isBefore(eve));
    final available = counted.fold(0, (n, day) => n + day.availableMinutes);
    final planned = _sum(counted.expand((day) => day.blocks));
    expect(planned, greaterThanOrEqualTo(available * .85));

    final regular = blocks
        .where((b) => b.activity != StudyActivity.mockExam && !_isCorrection(b))
        .toList();
    double share(String key) =>
        _sum(regular.where((b) => b.subjectKey == key)) / _sum(regular);
    expect(share('atu'), lessThanOrEqualTo(share('mat') + .02));
    expect(share('psico'), greaterThanOrEqualTo(.38));
  });

  test('a véspera só tem revisão leve', () {
    final eve = days.firstWhere((day) => day.date == DateTime.utc(2027, 1, 16));
    expect(eve.blocks, isNotEmpty);
    expect(eve.blocks.every(_isRecall), isTrue);
    expect(_sum(eve.blocks), lessThanOrEqualTo(60));
    final exam = days.firstWhere((day) => day.date == _examDate);
    expect(exam.blocks, isEmpty);
  });

  test('o motivo mostra o peso real na nota', () {
    String reasons(String key) => blocks
        .where((b) => b.subjectKey == key)
        .map((b) => b.reason)
        .join('\n');
    expect(reasons('psico'), contains('Vale cerca de 60% da sua nota e'));
    expect(reasons('mat'), contains('4% da sua nota (estimado)'));
  });
}

/// Plano legível para inspeção.
void _write(List<StudyCalendar> weeks, List<StudyCalendarBlock> blocks) {
  final out = StringBuffer('# Cenário CETREDE\n\n## Resumo\n');
  final bySubject = <String, int>{}, byActivity = <String, int>{};
  for (final b in blocks) {
    final subject = _isCorrection(b)
        ? 'Correção de simulado'
        : b.activity == StudyActivity.mockExam
        ? 'Simulado'
        : b.activity == StudyActivity.essay
        ? 'Redação'
        : _names[b.subjectKey]!;
    bySubject[subject] = (bySubject[subject] ?? 0) + b.minutes;
    final activity = _isCorrection(b) ? 'correction' : b.activity.name;
    byActivity[activity] = (byActivity[activity] ?? 0) + b.minutes;
  }
  final total = _sum(blocks);
  final regular = _sum(
    blocks.where(
      (b) => b.activity != StudyActivity.mockExam && !_isCorrection(b),
    ),
  );
  out.writeln('- Total: $total min (regular: $regular min)');
  for (final entry in bySubject.entries) {
    out.writeln(
      '- ${entry.key}: ${entry.value} min '
      '(${(entry.value * 100 / total).toStringAsFixed(1)}% do total, '
      '${(entry.value * 100 / regular).toStringAsFixed(1)}% do regular)',
    );
  }
  for (final entry in byActivity.entries) {
    out.writeln('- [${entry.key}]: ${entry.value} min');
  }
  String dates(bool Function(StudyCalendarBlock) test) => blocks
      .where(test)
      .map((b) => '${_label(b.date)} (${b.minutes})')
      .join(', ');
  out
    ..writeln(
      '- Diagnóstico: ${dates((b) => b.topic == diagnosticTopic)}; '
      'completos: ${dates(_isFullMock)}',
    )
    ..writeln('- Redações: ${dates((b) => b.activity == StudyActivity.essay)}');
  for (final (w, week) in weeks.indexed) {
    out.writeln('\n## Semana ${w + 1}');
    for (final day in week.days) {
      if (day.date.isAfter(_examDate)) continue;
      final label = _label(day.date);
      if (day.blocks.isEmpty) {
        out.writeln('- $label: (sem estudo)');
      }
      for (final b in day.blocks) {
        out.writeln(
          '- $label · ${b.minutes} min · ${_names[b.subjectKey]} · '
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
  File('build/cenario_cetrede.md').writeAsStringSync(out.toString());
}
