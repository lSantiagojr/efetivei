import '../../friends/domain/social.dart';

String letter(int? choice) =>
    choice == null ? 'não marcou' : String.fromCharCode(65 + choice);

class RoomReport {
  RoomReport(this.data, this.open);
  final Json data;
  final bool open;
  List<Json> get questions => rows(data['questions']);
  List<Json> get ranking =>
      rows(data['ranking']).toList()
        ..sort((a, b) => (a['rank'] as int).compareTo(b['rank']));
  bool get cancelled => data['me'] == null;
  Json get me => data['me'] as Json? ?? const {};
  Json? answer(Json person, Json q) =>
      rows(person['answers'])
          .where((a) => a['position'] == q['position'])
          .firstOrNull;
  List<Json> get review =>
      questions.where((q) => answer(me, q)?['correct'] != true).toList();
  List<Json> get mistakes =>
      review.where((q) => answer(me, q)?['choice'] != null).toList();
  String comparison(Json subject) {
    final items = questions.where(
      (q) => q['subject_key'] == subject['subject_key'],
    );
    final correct = items
        .where((q) => answer(me, q)?['correct'] == true)
        .length;
    return '$correct de ${items.length} · Você ${items.isEmpty ? 0 : (100 * correct / items.length).round()}% · Turma ${subject['accuracy_pct']}%';
  }

  List<String> get highlights {
    if (!open) return [];
    final result = <String>[];
    for (final (key, title, fast) in [
      ('correct', 'Mais acertos', false),
      (
        me.containsKey('finish_ms') ? 'finish_ms' : 'average_ms',
        'Mais rápido',
        true,
      ),
      ('guesses', 'Mais chutes', false),
      ('longest_streak', 'Maior sequência', false),
    ]) {
      final people = ranking
          .where((p) => p[key] != null && p[key] > 0)
          .toList();
      if (people.isEmpty) continue;
      people.sort(
        (a, b) => (fast ? 1 : -1) * (a[key] as num).compareTo(b[key]),
      );
      final names = people
          .where((p) => p[key] == people.first[key])
          .map((p) => p['name'])
          .join(', ');
      result.add('$title · $names');
    }
    return result;
  }
}
