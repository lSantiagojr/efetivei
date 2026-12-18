import 'package:efetivei/features/stats/domain/companion.dart';
import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/stats/domain/study_stats.dart';
import 'package:efetivei/features/study/domain/trail_sessions.dart';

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

Attempt attempt(int age, bool right) => (
  date: today.subtract(Duration(days: age)),
  subject: 'pt',
  topic: 'Crase',
  right: right,
);
const review = (
  title: 'Português · Crase',
  subject: 'pt',
  topic: 'Crase',
  reason: 'Retomada planejada.',
);
final cases = <String, void Function()>{
  'pessoa nova, primeiro nome e variação no mesmo dia': () {
    final first = Companion.choose(
      now: DateTime(2026, 1, 5, 9),
      name: 'Ana Luz',
      attempts: [],
    );
    check(first.greeting, 'Bom dia, Ana');
    check(first.action, NextStudy.choose);
    check(
      {
        for (var i = 0; i < 16; i++)
          Companion.choose(now: today, attempts: [], visit: i).message,
      }.length,
      16,
    );
  },
  'retomada após dias sem cobrança antes das revisões': () {
    final voice = Companion.choose(
      now: today,
      attempts: [attempt(4, false)],
      review: review,
    );
    check(voice.action, NextStudy.short);
    check(voice.message.contains('de novo'), true);
  },
  'sem prova marcada e com sequência': () {
    final voice = Companion.choose(
      now: today,
      attempts: [attempt(0, true), attempt(1, true)],
    );
    check(voice.context, 'Você estudou 2 dias seguidos.');
  },
  'erros recorrentes filtram assunto e ignoram a semana anterior': () {
    final attempts = [attempt(1, false), attempt(2, false), attempt(7, false)];
    final voice = Companion.choose(now: today, attempts: attempts);
    check(voice.action, NextStudy.focus);
    check(voice.topic, 'Crase');
    check(voice.subject, 'pt');
    check(voice.message.contains('2 vezes'), true);
    check(
      Companion.choose(now: today, attempts: attempts, review: review).action,
      NextStudy.review,
    );
  },
  'revisão cita assunto, dia e acertos da última prática correspondente': () {
    final voice = Companion.choose(
      now: today,
      review: review,
      attempts: [
        attempt(1, true),
        (date: today, subject: 'pt', topic: 'Regência', right: true),
        attempt(1, false),
        attempt(2, true),
      ],
    );
    check(voice.action, NextStudy.review);
    check(voice.message.contains('Português · Crase'), true);
    check(voice.message.contains('Ontem, você acertou 1 de 2 questões'), true);
    final noHistory = Companion.choose(now: today, review: review);
    check(noHistory.action, NextStudy.short);
    check(
      Companion.choose(now: today, attempts: [], review: review).action,
      NextStudy.choose,
    );
  },
  'evolução só com amostras suficientes nas duas semanas': () {
    final attempts = [
      for (var i = 0; i < 10; i++) attempt(7, i < 5),
      for (var i = 0; i < 10; i++) attempt(0, true),
    ];
    check(
      Companion.choose(
        now: today,
        attempts: attempts,
      ).message.contains('50% para 100%'),
      true,
    );
    attempts.removeLast();
    check(
      Companion.choose(now: today, attempts: attempts).message.contains('%'),
      false,
    );
  },
  'dados indisponíveis não pressupõem primeiro acesso': () {
    final voice = Companion.choose(now: today);
    check(voice.action, NextStudy.short);
    check(voice.context, '');
    check(voice.message.endsWith('?'), true);
    check(
      Companion.choose(now: today, exam: DateTime(2026, 1, 6)).context,
      'A prova é amanhã.',
    );
  },
  'sessões preservam minutos e não passam de 50': () {
    check(studySessions(315).join(','), '50,50,50,50,50,50,15');
    check(studySessions(100).join(','), '50,50');
    check(studySessions(1).single, 1);
  },
  'leitura semanal compara desempenho e sugere matéria disponível': () {
    final report = calculate([
      for (var i = 0; i < 10; i++)
        answer(day: DateTime(2026, 1, 1), selected: i < 5 ? 'A' : 'B'),
      for (var i = 0; i < 10; i++) answer(),
    ]);
    check(
      report.reading.message.contains('50% na semana passada para 100%'),
      true,
    );
    check(report.reading.focus?.practiceKey, 'pt');
  },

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
