typedef Attempt = ({DateTime date, String subject, String topic, bool right});

enum NextStudy { short, choose, review, focus }

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

class Companion {
  const Companion(
    this.greeting,
    this.context,
    this.message,
    this.action, {
    this.subject,
    this.topic,
  });
  final String greeting, context, message;
  final NextStudy action;
  final String? subject, topic;

  /// Uma visita escolhe uma frase. Reconstruções da mesma tela mantêm a escolha.
  static Companion choose({
    required DateTime now,
    String? name,
    DateTime? exam,
    Iterable<DateTime> activity = const [],
    List<Attempt>? attempts,
    int reviews = 0,
    int visit = 0,
  }) {
    final today = _day(now);
    final salutation = now.hour < 5
        ? 'Olá'
        : now.hour < 12
        ? 'Bom dia'
        : now.hour < 18
        ? 'Boa tarde'
        : 'Boa noite';
    final first = name?.trim().split(RegExp(r'\s+')).first;
    final greeting = first == null || first.isEmpty
        ? '$salutation!'
        : '$salutation, $first';
    final days = exam == null ? null : _day(exam).difference(today).inDays;
    final ages = <int>{};
    final misses = <(String, String), int>{};
    final recent = <bool>[], previous = <bool>[];
    for (final date in activity) {
      final age = today.difference(_day(date)).inDays;
      if (age >= 0) ages.add(age);
    }
    for (final a in attempts ?? const <Attempt>[]) {
      final age = today.difference(_day(a.date)).inDays;
      if (age < 0) continue;
      ages.add(age);
      if (age >= 14) continue;
      if (age >= 7) {
        previous.add(a.right);
        continue;
      }
      recent.add(a.right);
      if (!a.right && a.subject.isNotEmpty && a.topic.trim().isNotEmpty) {
        misses.update((a.subject, a.topic), (v) => v + 1, ifAbsent: () => 1);
      }
    }
    var streak = 0;
    final offset = ages.contains(0) ? 0 : 1;
    while (ages.contains(streak + offset)) {
      streak++;
    }
    final context = [
      if (days == 0)
        'A prova é hoje.'
      else if (days == 1)
        'A prova é amanhã.'
      else if (days != null && days > 1)
        'Faltam $days dias para a prova.',
      if (streak > 1) 'Você estudou $streak dias seguidos.',
    ].join(' ');
    // Depois da última combinação, mantenha o convite em vez de reiniciar o ciclo.
    final index = visit.clamp(0, 15);
    final intro = [
      '',
      'Você escolhe o ritmo. ',
      'Sem pressa. ',
      'Um passo por vez. ',
    ][index ~/ 4];
    String vary(List<String> choices) =>
        choices[(today.day + index) % choices.length];
    final question = vary([
      'Que tal uma rodada curta?',
      'Vamos de até cinco questões?',
      'Bora praticar um pouco?',
      'Quer fazer um treino rápido?',
    ]);
    Companion suggest(
      String fact,
      NextStudy action, {
      (String, String)? focus,
    }) => Companion(
      greeting,
      context,
      '$fact $intro$question'.trim(),
      action,
      subject: focus?.$1,
      topic: focus?.$2,
    );
    // Retomada, revisão agendada, dificuldade recente, avanço e convite livre.
    if (attempts != null && ages.isNotEmpty && ages.every((n) => n >= 3)) {
      return suggest(
        'Que bom te ver de novo. Vamos no seu ritmo.',
        NextStudy.short,
      );
    }
    if (reviews > 0) {
      final invitation = vary([
        'Vamos começar por aí?',
        'Quer revisar agora?',
        'Bora retomar esse conteúdo?',
        'Que tal abrir a revisão?',
      ]);
      return Companion(
        greeting,
        context,
        '${reviews == 1 ? 'Há uma revisão' : 'Há $reviews revisões'} no plano de hoje. $intro$invitation',
        NextStudy.review,
      );
    }
    if (attempts == null) return suggest('', NextStudy.short);
    if (ages.isEmpty) {
      final invitation = vary([
        'Por qual matéria você quer começar?',
        'Que tal escolher um assunto para conhecer o treino?',
        'Vamos montar uma rodada?',
        'O que você tem vontade de estudar hoje?',
      ]);
      return Companion(
        greeting,
        context,
        '$intro$invitation',
        NextStudy.choose,
      );
    }
    final topics = misses.entries.where((e) => e.value >= 2).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (topics.isNotEmpty) {
      final most = topics.first;
      return suggest(
        '${most.key.$2} te pegou ${most.value} vezes nos últimos 7 dias.',
        NextStudy.focus,
        focus: most.key,
      );
    }
    int percent(List<bool> sample) =>
        (100 * sample.where((v) => v).length / sample.length).round();
    if (recent.length >= 10 &&
        previous.length >= 10 &&
        percent(recent) > percent(previous)) {
      return suggest(
        'Seus acertos subiram de ${percent(previous)}% para ${percent(recent)}% nos últimos 7 dias em relação aos 7 anteriores.',
        NextStudy.short,
      );
    }
    return suggest('', NextStudy.short);
  }
}

List<int> studySessions(int minutes) => [
  for (var left = minutes; left > 0; left -= 50) left > 50 ? 50 : left,
];
