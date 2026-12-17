import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/stats/domain/study_stats.dart';

final today = DateTime(2026, 1, 5);

Answer answer({
  String subject = 'pt',
  String mode = 'practice',
  String selected = 'A',
  bool guessed = false,
  int? seconds,
  DateTime? day,
}) => (
  subject: subject,
  localDate: day ?? today,
  mode: mode,
  selected: selected,
  expected: 'A',
  guessed: guessed,
  seconds: seconds,
);

StudyStats calculate(
  List<Answer> answers, {
  Map<String, SubjectLevel> levels = const {'catalog:pt': SubjectLevel.medium},
  Map<String, List<String>> links = const {},
}) => StudyStats(
  today: today,
  levels: levels,
  subjectName: (id) => id,
  bank: const {
    'pt': 'Português',
    'mat': 'Matemática',
    'dir': 'Direito',
    'geo': 'Geografia',
  },
  answers: answers,
  links: links,
);

void check(Object? actual, Object? expected) {
  if (actual != expected) {
    throw StateError('Esperado $expected, obtido $actual');
  }
}

final cases = <String, void Function()>{
  'matéria criada pelo edital usa as respostas do banco ligado': () {
    final report = calculate(
      [answer(), answer(subject: 'mat')],
      levels: const {'uuid-edital': SubjectLevel.medium},
      links: const {
        'uuid-edital': ['pt'],
      },
    );
    final subject = report.subjects['uuid-edital']!;
    check(subject.score.total, 1);
    check(subject.practiceKey, 'pt');
    check(report.overall.total, 1);
    check(report.suggestions.single.practiceKey, 'pt');
  },
  '9 respostas não dão percentual e 10 dão 70%': () {
    final samples = [
      for (var i = 0; i < 6; i++) answer(),
      answer(mode: 'errors', selected: 'B'),
      answer(mode: 'favorites', selected: 'B'),
      answer(mode: 'sala', guessed: true, selected: 'B'),
      answer(mode: 'mock', selected: '', seconds: 75),
      answer(subject: 'mat'),
    ];
    final early = calculate(samples);
    check(early.overall.total, 9);
    check(early.subjects['pt']!.score.percent, null);
    check(early.overall.meanSeconds, null);
    final report = calculate([
      ...samples,
      answer(mode: 'mock', guessed: true, seconds: 12),
    ]);
    final pt = report.subjects['pt']!;
    check(pt.name, 'Português');
    check(pt.score.percent, 70);
    check(report.overall.guesses, 2);
    check(report.overall.correctGuesses, 1);
    check(report.modes[StudyMode.practice]!.total, 8);
    check(report.modes[StudyMode.room]!.total, 1);
    check(report.modes[StudyMode.mock]!.correct, 1);
    // 11 acertos iniciais + 6 sem chute em 20 + 10 respostas.
    check(pt.mastery, 17 / 30);
  },
  'segunda abre a semana e a média usa só tempos registrados': () {
    final report = calculate([
      answer(day: DateTime(2026, 1, 4, 23, 59), mode: 'mock', seconds: 11),
      answer(mode: 'mock', seconds: 20),
      answer(mode: 'mock', seconds: 0),
      answer(day: DateTime(2025, 12, 14)),
    ]);
    check(report.overall.meanSeconds, 16);
    check(report.overall.timed, 2);
    check(report.weeks.length, 4);
    check(report.weeks.values.map((s) => s.total).join(','), '0,0,1,2');
    check(report.overall.total, 4);
  },
  'sugestões seguem o domínio e excluem matérias sem banco': () {
    final report = calculate(
      [answer(subject: 'dir', selected: 'B')],
      levels: const {
        'custom:1': SubjectLevel.never,
        'pt': SubjectLevel.easy,
        'mat': SubjectLevel.hard,
        'dir': SubjectLevel.hard,
        'geo': SubjectLevel.medium,
      },
    );
    check(report.subjects.length, 5);
    check(report.suggestions.map((s) => s.key).join(','), 'dir,mat,geo');
    check(report.subjects['geo']!.score.percent, null);
  },
  'sem objetivo usa o histórico geral e não inventa sugestões': () {
    final report = calculate([
      answer(),
      answer(subject: 'mat'),
    ], levels: const {});
    check(report.overall.total, 2);
    check(report.suggestions.length, 0);
    check(calculate([]).overall.percent, null);
  },
};

void main() {
  for (final run in cases.values) {
    run();
  }
}
