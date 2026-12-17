import '../../goal/domain/goal.dart';
import '../../planner/domain/study_method.dart' show subjectMastery;

enum StudyMode { practice, mock, room }

typedef Answer = ({
  String? subject,
  DateTime localDate,
  String mode,
  String selected,
  String expected,
  bool guessed,
  int? seconds,
});

class Score {
  int _total = 0, _correct = 0, _guesses = 0, _lucky = 0;
  int _seconds = 0, _timed = 0;
  int get total => _total;
  int get correct => _correct;
  int get guesses => _guesses;
  int get correctGuesses => _lucky;
  int get confidentCorrect => _correct - _lucky;
  int get timed => _timed;
  int? get meanSeconds => _timed == 0 ? null : (_seconds / _timed).round();
  double? get accuracy => total < 10 ? null : correct / total;
  int? get percent => accuracy == null ? null : (accuracy! * 100).round();

  void _add(Answer a) {
    _total++;
    final right = a.selected == a.expected;
    if (right) _correct++;
    if (a.guessed) {
      _guesses++;
      if (right) _lucky++;
    }
    if (a.seconds case final seconds? when seconds > 0) {
      _timed++;
      _seconds += seconds;
    }
  }
}

class SubjectStats {
  SubjectStats(this.key, this.name, this.level, this.practiceKey);
  final String key, name;
  final SubjectLevel level;

  /// Matéria do banco que abre o treino; nula quando não há questões.
  final String? practiceKey;
  bool get available => practiceKey != null;
  final score = Score();

  // Chutes certos valem no placar, mas não como domínio para o plano.
  double get mastery =>
      subjectMastery(level, score.total, score.confidentCorrect);
}

String _key(String id) => id.replaceFirst(RegExp('^catalog:'), '');

// Aritmética de datas civis, sem perder um dia na mudança de fuso.
DateTime _monday(DateTime local) =>
    DateTime.utc(local.year, local.month, local.day - local.weekday + 1);

class StudyStats {
  StudyStats({
    required DateTime today,
    required Map<String, SubjectLevel> levels,
    required String Function(String) subjectName,
    required Map<String, String> bank,
    required Iterable<Answer> answers,

    /// Liga a matéria do objetivo às do banco (`bankSubjects`). Matéria de
    /// edital lido tem código próprio e só casa com o banco por aqui.
    Map<String, List<String>> links = const {},
  }) {
    final byBank = <String, List<SubjectStats>>{};
    final monday = _monday(today);
    for (var i = 3; i >= 0; i--) {
      weeks[monday.subtract(Duration(days: 7 * i))] = Score();
    }
    for (final entry in levels.entries) {
      final key = _key(entry.key);
      final label = subjectName(entry.key);
      final linked = {key, ...?links[entry.key]};
      final subject = subjects[key] = SubjectStats(
        key,
        label == entry.key ? bank[key] ?? label : label,
        entry.value,
        linked.where(bank.containsKey).firstOrNull,
      );
      for (final id in linked) {
        (byBank[id] ??= []).add(subject);
      }
    }
    for (final a in answers) {
      if (a.selected.isEmpty) continue;
      final matches = byBank[a.subject] ?? const <SubjectStats>[];
      if (subjects.isNotEmpty && matches.isEmpty) continue;
      final mode = switch (a.mode) {
        'mock' => StudyMode.mock,
        'sala' => StudyMode.room,
        _ => StudyMode.practice,
      };
      overall._add(a);
      for (final subject in matches) {
        subject.score._add(a);
      }
      modes[mode]!._add(a);
      weeks[_monday(a.localDate)]?._add(a);
    }
    final candidates = subjects.values.where((s) => s.available).toList()
      ..sort((a, b) {
        final rank = a.mastery.compareTo(b.mastery);
        if (rank != 0) return rank;
        final count = a.score.total.compareTo(b.score.total);
        return count != 0 ? count : a.name.compareTo(b.name);
      });
    suggestions = candidates.take(3).toList();
  }

  final overall = Score();
  final subjects = <String, SubjectStats>{};
  final weeks = <DateTime, Score>{};
  final modes = {for (final mode in StudyMode.values) mode: Score()};
  late final List<SubjectStats> suggestions;
}

extension StatsReading on StudyStats {
  ({String message, SubjectStats? focus}) get reading {
    final last = weeks.values.last.percent;
    final before = weeks.values.elementAt(weeks.length - 2).percent;
    final attention =
        subjects.values
            .where(
              (s) => s.available && s.score.confidentCorrect < s.score.total,
            )
            .toList()
          ..sort((a, b) => a.mastery.compareTo(b.mastery));
    final focus = attention.firstOrNull ?? suggestions.firstOrNull;
    final message = [
      if (last != null && before != null)
        last > before
            ? 'Seus acertos subiram de $before% na semana passada para $last% nesta semana.'
            : 'Você teve $before% de acertos na semana passada e $last% nesta semana.'
      else if (overall.total == 0)
        'Vamos fazer uma rodada para descobrir por onde seguir?'
      else if (overall.total == overall.correct)
        'Até aqui, todas as suas respostas estão certas.'
      else
        'Ainda é cedo para comparar as semanas.',
      if (attention.isNotEmpty)
        'Vale revisar ${focus!.name}. Foram ${focus.score.confidentCorrect} acertos sem chute em ${focus.score.total} respostas.'
      else if (overall.total > 0 && overall.guesses > 0)
        'Que tal rever as questões em que você chutou?'
      else if (overall.total > 0 && overall.correct < overall.total)
        'Vamos praticar o que ficou em dúvida?',
    ].join(' ');
    return (message: message, focus: focus);
  }
}
