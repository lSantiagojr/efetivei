import '../../friends/domain/social.dart';

String letter(int? choice) =>
    choice == null ? 'não marcou' : String.fromCharCode(65 + choice);

class RoomReport {
  RoomReport(this.data, this.open);
  final Json data;
  final bool open;
  late final List<Json> questions = rows(data['questions']);
  List<Json> get ranking =>
      rows(data['ranking']).toList()
        ..sort((a, b) => (a['rank'] as int).compareTo(b['rank']));
  bool get cancelled => data['me'] == null;
  Json get me => data['me'] as Json? ?? const {};
  final _answers = Map<Json, Map<int, Json>>.identity();
  Json? answer(Json person, Json q) {
    if (!open && !identical(person, me)) return null;
    final lookup = _answers.putIfAbsent(
      person,
      () => {for (final a in rows(person['answers'])) a['position'] as int: a},
    );
    return lookup[q['position']];
  }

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

  bool _hasHits(Json person) => (person['correct'] as int? ?? 0) > 0;
  List<Json> get podium => _hasHits(me)
      ? ranking.where((p) => p['rank'] <= 3 && _hasHits(p)).toList()
      : [];
  bool get celebrate => _hasHits(me) && me['rank'] is int && me['rank'] <= 3;
  String get message {
    final rank = me['rank'];
    if (rank == null) return 'Vamos rever a rodada?';
    final first = (me['name'] as String? ?? '').trim().split(' ').first;
    final prefix = first.isEmpty ? '' : '$first, ';
    if (!_hasHits(me)) {
      return '${first.isEmpty ? 'Desta' : '${prefix}desta'} vez foram 0 acertos. '
          'Vamos rever as questões?';
    }
    final tied = ranking.where((p) => p['rank'] == rank).length > 1;
    final variants = switch ((ranking.length, tied, rank)) {
      (1, _, _) => [
        'você fez a rodada solo. Vamos rever?',
        'rodada solo concluída. Que tal chamar a turma?',
      ],
      (_, true, _) => [
        'empate em $rankº lugar!',
        'você dividiu o $rankº lugar na sala.',
      ],
      (2, _, 1) => ['você liderou a dupla!', 'primeiro lugar no duelo!'],
      (2, _, _) => [
        'você ficou em segundo na dupla. Bora de revanche?',
        'segundo lugar no duelo. Vamos treinar?',
      ],
      (_, _, 1) => ['medalha de ouro!', 'você ficou em primeiro lugar!'],
      (_, _, 2) => ['medalha de prata!', 'segundo lugar na sala!'],
      (_, _, 3) => ['medalha de bronze!', 'terceiro lugar na sala!'],
      _ => [
        'você ficou em $rankº. Vamos escolher o próximo treino?',
        '$rankº lugar na rodada. Bora rever as questões?',
      ],
    };
    final text =
        variants[(data['id'] ?? me['correct']).hashCode.abs() %
            variants.length];
    return prefix.isEmpty
        ? text[0].toUpperCase() + text.substring(1)
        : prefix + text;
  }

  int hits(Json person, Json subject) => questions
      .where(
        (q) =>
            q['subject_key'] == subject['subject_key'] &&
            answer(person, q)?['correct'] == true,
      )
      .length;
  int size(Json subject) =>
      questions.where((q) => q['subject_key'] == subject['subject_key']).length;
  late final List<Json> scores = _scores();
  List<Json> _scores() {
    final result = rows(data['subjects']).where((s) => size(s) > 0).toList();
    result.sort(
      (a, b) => (hits(me, b) * size(a)).compareTo(hits(me, a) * size(b)),
    );
    return result;
  }

  // Com uma matéria só, ela não pode ser a melhor e a pior ao mesmo tempo.
  Json? get weak =>
      scores.skip(1).where((s) => hits(me, s) < size(s)).lastOrNull;
  String ahead(Json subject) {
    final count = hits(me, subject);
    if (!open) {
      final pct = subject['accuracy_pct'];
      return ranking.length > 1 &&
              pct is num &&
              count * 100 > pct * size(subject)
          ? 'Acima da média da turma'
          : '';
    }
    final names = [
      for (final p in ranking)
        if (p['id'] != me['id'] &&
            p['answers'] is List &&
            questions
                .where((q) => q['subject_key'] == subject['subject_key'])
                .every((q) => answer(p, q) != null) &&
            p['name'] != null &&
            hits(p, subject) < count)
          p['name'],
    ];
    return names.isEmpty ? '' : 'À frente de ${names.join(', ')}';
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
