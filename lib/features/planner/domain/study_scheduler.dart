part of 'study_calendar.dart';

/// Tópico de uma matéria nos dois acervos: o nome pode mudar entre leitura e
/// questões, a chave sem acentos não.
typedef _Topic = ({String key, String? reading, String? practice});

/// Contatos de estudo novo (leitura ou questões) com um tópico.
typedef _Contact = ({Set<StudyActivity> done, DateTime last});

typedef _Pick = ({StudyActivity activity, String? topic, bool fresh});
typedef _Review = (String subject, StudyActivity activity, String? topic);

const _sevenDays = Duration(days: 7);

/// Fatia a partir da qual a matéria não cede o lugar ao piso de contato.
const _dominant = 0.35;

/// Abaixo disso o dia comporta uma matéria só.
const _shortDayLimit = 50;

String _key(String? topic) => topic == null ? '' : fold(topic);
int _floor5(int minutes) => minutes <= 0 ? 0 : minutes ~/ 5 * 5;
DateTime _latest(DateTime? a, DateTime b) => a == null || b.isAfter(a) ? b : a;

/// Bloco da prova toda, que não conta no tempo de nenhuma matéria.
bool _isWholeExam(StudyCalendarBlock block) =>
    block.subjectKey == wholeExamKey ||
    block.activity == StudyActivity.mockExam ||
    block.activity == StudyActivity.essay;

bool _isRecall(StudyActivity activity) =>
    activity == StudyActivity.review || activity == StudyActivity.flashcards;

/// Memória do plano: o que já foi estudado, quanto tempo cada matéria recebeu
/// e quando vieram simulado, correção e redação.
final class _Week {
  _Week(
    this.goal,
    this.strategy,
    this.inventory,
    this.reviewOnly,
    this.start,
    this.typicalWeek,
    Iterable<StudyCalendarBlock> history,
  ) {
    for (final entry in goal.levels.entries) {
      final source = inventory[entry.key];
      mastery[entry.key] = subjectMastery(
        entry.value,
        source?.attempted ?? 0,
        source?.correct ?? 0,
      );
      for (final topic in source?.studiedTopics ?? const <String>[]) {
        contacts[(entry.key, _key(topic))] = (
          done: {StudyActivity.questions},
          last: DateTime.utc(1),
        );
      }
    }
    _weigh();
    final past = history.toList()..sort((a, b) => a.date.compareTo(b.date));
    firstDay = past.isEmpty ? start : past.first.date;
    for (final block in past) {
      record(block.date, [block]);
    }
  }

  final Goal goal;
  final StudyStrategy strategy;
  final Map<String, StudyInventory> inventory;
  final bool reviewOnly;
  final DateTime start;

  /// Minutos de estudo de uma semana normal do aluno.
  final int typicalWeek;

  final mastery = <String, double>{};
  final weight = <String, double>{};
  final priority = <String, double>{};

  /// Fatia do tempo de estudo que cada matéria deve receber.
  late final Map<String, double> target;

  final lastSeen = <String, DateTime>{};
  final minutesBySubject = <String, int>{};
  final contacts = <(String, String), _Contact>{};
  final reviewed = <(String, StudyActivity, String), DateTime>{};
  final uses = <(String, StudyActivity), int>{};
  final _topicCache = <String, List<_Topic>>{};
  late final DateTime firstDay;
  int theoryMinutes = 0, questionMinutes = 0;

  DateTime? lastFullMock, lastMock, lastCorrection, lastEssay, lastRewrite;
  int essays = 0;

  // Decidido para a janela em [planSpecials].
  DateTime? mockDate, essayDate;
  int mockMinutes = 0;
  bool diagnostic = false, rewriteDue = false;
  String? mockId;
  CalendarIssueKind? mockProblem, essayProblem;
  int? mockNeeds;

  void _weigh() {
    final weights = {
      for (final key in goal.levels.keys)
        key: (inventory[key]?.weight ?? 1).toDouble(),
    };
    final total = weights.values.fold(0.0, (a, b) => a + b);
    for (final key in goal.levels.keys) {
      weight[key] = weights[key]! / total;
      priority[key] = subjectPriority(weight[key]!, mastery[key]!);
    }
    final required = [
      for (final key in goal.levels.keys)
        if (inventory[key]?.minimumCorrect != null) key,
    ];
    // Matéria eliminatória não fica abaixo da média. Quando todas são, o piso
    // apagaria a diferença de peso; o contato periódico já as protege.
    if (required.isNotEmpty && required.length < priority.length) {
      final mean = priority.values.fold(0.0, (a, b) => a + b) / priority.length;
      for (final key in required) {
        priority[key] = max(priority[key]!, mean);
      }
    }
    target = cappedShares(
      priority,
      heavy: {
        for (final key in goal.levels.keys)
          if ((inventory[key]?.examShare ?? 0) >= heavyShare) key,
      },
    );
  }

  int? _daysToExam(DateTime date) => goal.examDate == null
      ? null
      : _civil(goal.examDate!).difference(date).inDays;

  // ---------------------------------------------------------------- memória

  void record(DateTime date, List<StudyCalendarBlock> blocks) {
    for (final block in blocks) {
      final subject = block.subjectKey;
      uses.update((subject, block.activity), (n) => n + 1, ifAbsent: () => 1);
      if (block.activity == StudyActivity.mockExam) {
        lastMock = _latest(lastMock, date);
        if (block.topic != diagnosticTopic) {
          lastFullMock = _latest(lastFullMock, date);
        }
      } else if (block.activity == StudyActivity.essay) {
        if (block.minutes <= maxPracticeBlock) {
          lastRewrite = _latest(lastRewrite, date);
        } else {
          lastEssay = _latest(lastEssay, date);
          essays++;
        }
      } else if (subject == wholeExamKey) {
        lastCorrection = _latest(lastCorrection, date);
      }
      if (_isWholeExam(block)) continue;
      final key = (subject, _key(block.topic));
      if (block.activity == StudyActivity.theory ||
          block.activity == StudyActivity.questions) {
        contacts[key] = (
          done: {...?contacts[key]?.done, block.activity},
          last: date,
        );
        if (block.activity == StudyActivity.theory) {
          theoryMinutes += block.minutes;
        } else {
          questionMinutes += block.minutes;
        }
      } else if (_isRecall(block.activity)) {
        reviewed[(subject, block.activity, key.$2)] = date;
      }
      lastSeen[subject] = date;
      minutesBySubject.update(
        subject,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
    }
  }

  // ------------------------------------------------- simulados e redação

  /// Escolhe o dia do simulado e o da redação da janela. [open] traz as datas
  /// com tempo; a janela termina antes de [end].
  void planSpecials(
    List<(DateTime, int)> open,
    List<StudyCalendarBlock> reserved,
    DateTime end,
  ) {
    final weekAgo = end.subtract(_sevenDays);
    if (!reserved.any((b) => b.activity == StudyActivity.mockExam)) {
      _planMock(open);
    }
    if (goal.essay != true) return;
    rewriteDue =
        lastEssay != null &&
        lastEssay!.isBefore(weekAgo) &&
        (lastRewrite == null || !lastRewrite!.isAfter(lastEssay!));
    final done =
        reserved.any(
          (b) =>
              b.activity == StudyActivity.essay && b.minutes > maxPracticeBlock,
        ) ||
        (lastEssay != null && !lastEssay!.isBefore(weekAgo));
    if (done || open.isEmpty) return;
    if (_themes().isEmpty) {
      essayProblem = CalendarIssueKind.missingContent;
      return;
    }
    final eligible = [
      for (final (date, available) in open)
        if (date != mockDate && (_daysToExam(date) ?? 99) > 2)
          (date, studyBudget(available)),
    ];
    // Sem um dia de 50 min, uma redação um pouco mais curta ainda vale.
    for (final minimum in [minEssayBlock, minDeepBlock]) {
      final fits = eligible.where((day) => day.$2 >= minimum).toList();
      if (fits.isEmpty) continue;
      // O dia de mais tempo; no empate, o mais tarde na semana.
      essayDate = fits.reduce((a, b) => b.$2 >= a.$2 ? b : a).$1;
      return;
    }
    if (eligible.isNotEmpty) essayProblem = CalendarIssueKind.insufficientTime;
  }

  List<String> _themes() => {
    for (final key in goal.levels.keys)
      ...?inventory[key]?.topics[StudyActivity.essay]?.whereType<String>(),
  }.toList();

  void _planMock(List<(DateTime, int)> open) {
    if (open.isEmpty) return;
    final exams = {
      for (final key in goal.levels.keys) ...?inventory[key]?.mockExams,
    };
    if (exams.isEmpty) {
      mockProblem = CalendarIssueKind.missingContent;
      return;
    }
    final exam = exams.entries.first;
    final full = exam.value ?? goal.durationMinutes ?? 0;
    if (full <= 0) {
      mockProblem = CalendarIssueKind.missingDuration;
      return;
    }
    mockId = exam.key;
    final left = _daysToExam(open.first.$1);
    final beginning =
        lastMock == null && !firstDay.isBefore(start.subtract(_sevenDays));
    if (beginning && full > maxDiagnosticBlock && (left == null || left > 14)) {
      final options = [
        for (final (date, available) in open)
          (
            date,
            _floor5(
              min(min(maxDiagnosticBlock, full ~/ 2), studyBudget(available)),
            ),
          ),
      ];
      final chosen =
          options.where((day) => day.$2 >= 90).firstOrNull ??
          options.reduce((a, b) => b.$2 > a.$2 ? b : a);
      if (chosen.$2 >= minDeepBlock) {
        mockDate = chosen.$1;
        mockMinutes = chosen.$2;
        diagnostic = true;
      }
      return;
    }
    // No máximo cerca de 20% do tempo das duas semanas.
    if (full * 5 > typicalWeek * 2) return;
    bool eligible(DateTime date) {
      final left = _daysToExam(date);
      // Contando de trás para frente: o último cai de 7 a 13 dias antes.
      if (left != null && (left < 7 || (left - 7) % mockSpacingDays >= 7)) {
        return false;
      }
      return (lastFullMock == null ||
              date.difference(lastFullMock!).inDays >= mockSpacingDays) &&
          (lastMock == null || date.difference(lastMock!).inDays >= 7);
    }

    final days = [
      for (final day in open)
        if (eligible(day.$1)) day,
    ];
    if (days.isEmpty) return;
    final best = days.reduce((a, b) => b.$2 > a.$2 ? b : a);
    if (best.$2 < full) {
      mockProblem = CalendarIssueKind.insufficientTime;
      mockNeeds = full;
      return;
    }
    mockDate = best.$1;
    mockMinutes = full;
  }

  void _placeSpecials(_DayPlan plan) {
    if (mockProblem case final kind?) {
      plan.issue(kind, activity: StudyActivity.mockExam, minutes: mockNeeds);
    }
    if (essayProblem case final kind?) {
      plan.issue(kind, activity: StudyActivity.essay);
    }
    mockProblem = essayProblem = null;

    final date = plan.date;
    final budget = studyBudget(plan.available);
    final limit = maxActivities(plan.available);
    int free() => max(0, min(budget - plan.usedMinutes, plan.largestGap));

    if (date == mockDate &&
        plan.usedMinutes + mockMinutes <= maxDailyStudy &&
        plan.blocks.length < limit) {
      final placed = plan.place(
        (
          wholeExamKey,
          StudyActivity.mockExam,
          diagnostic ? diagnosticTopic : null,
          mockId,
        ),
        mockMinutes,
        diagnostic ? diagnosticReason : mockExamReason,
      );
      if (!placed) {
        plan.issue(
          CalendarIssueKind.insufficientTime,
          activity: StudyActivity.mockExam,
          minutes: mockMinutes,
        );
      }
      return;
    }

    final pending =
        lastMock != null &&
        lastMock!.isBefore(date) &&
        (lastCorrection == null || !lastCorrection!.isAfter(lastMock!));
    if (pending && plan.blocks.length < limit) {
      final length = _floor5(
        min(budget >= 100 ? maxCorrectionBlock : 30, free()),
      );
      if (length >= minCorrectionBlock) {
        plan.place(
          (wholeExamKey, StudyActivity.review, null, null),
          length,
          mockReviewReason,
        );
      }
    }

    if (goal.essay != true) return;
    final themes = _themes();
    if (themes.isEmpty) return;
    String theme(int index) => themes[index % themes.length];
    if (rewriteDue &&
        plan.blocks.length < limit &&
        free() >= minCorrectionBlock &&
        (_daysToExam(date) ?? 99) > 1 &&
        plan.place(
          (wholeExamKey, StudyActivity.essay, theme(essays - 1), null),
          min(rewriteBlock, _floor5(free())),
          rewriteReason,
        )) {
      rewriteDue = false;
    }
    if (date != essayDate || plan.blocks.length >= limit) return;
    final sources = [for (final key in goal.levels.keys) ?inventory[key]];
    final wanted = _floor5(
      (sources.firstOrNull?.essayMinutes ?? maxEssayBlock).clamp(
        minEssayBlock,
        maxEssayBlock,
      ),
    );
    final length = min(wanted, _floor5(free()));
    final share = sources.map((s) => s.essayShare).nonNulls.firstOrNull;
    if (length < minDeepBlock ||
        !plan.place(
          (wholeExamKey, StudyActivity.essay, theme(essays), null),
          length,
          share == null
              ? essayReason
              : 'Redação vale ${shareText(share, estimated: false)}: '
                    'treine toda semana',
        )) {
      plan.issue(
        CalendarIssueKind.insufficientTime,
        activity: StudyActivity.essay,
        minutes: wanted,
      );
    }
  }

  // ------------------------------------------------------------------- dia

  /// Distribui o dia e devolve a primeira matéria estudada, para o ciclo.
  String? schedule(_DayPlan plan, List<String> order) {
    final daysToExam = _daysToExam(plan.date);
    final eve = daysToExam != null && daysToExam <= 1;
    final budget = studyBudget(plan.available);
    final limit = maxActivities(plan.available);

    for (final subject in order) {
      _reportMissing(plan, subject, max(0, budget - plan.usedMinutes));
    }
    if (!reviewOnly && !eve) _placeSpecials(plan);

    int free() => max(0, min(budget - plan.usedMinutes, plan.largestGap));
    if (reviewOnly || eve) {
      String? first;
      var spent = 0;
      while (plan.blocks.length < limit) {
        final room = eve ? min(free(), maxExamEveStudy - spent) : free();
        final length = _floor5(min(maxReviewBlock, room));
        if (length < minReviewBlock) break;
        final item = _nextReview(plan, order);
        if (item == null || !_putReview(plan, item, length, eve)) break;
        spent += length;
        first ??= item.$1;
      }
      _reportShort(plan, order, free());
      return first;
    }

    // Revisões curtas: uma por dia, duas nos dias longos da reta final.
    final average = mastery.values.fold(0.0, (a, b) => a + b) / mastery.length;
    final mix = activityMix(
      focus: strategy.focus,
      daysToExam: daysToExam,
      mastery: average,
    );
    final late = mix.review >= 30;
    // Dia curto: a revisão é da própria matéria estudada e vem depois dela.
    final short =
        budget >= minPracticeBlock + minReviewBlock && budget < _shortDayLimit;
    var reviews = short ? 0 : (late && budget >= 150 ? 2 : 1);
    String? first;
    void review() {
      while (reviews > 0 && plan.blocks.length < limit) {
        final length = _floor5(
          min(late || budget >= 150 ? maxReviewBlock : minReviewBlock, free()),
        );
        if (length < minReviewBlock) break;
        // A revisão não tira do dia a única sessão de estudo novo.
        if (budget >= minPracticeBlock &&
            free() - length < minPracticeBlock &&
            plan.blocks.every(_isWholeExam)) {
          break;
        }
        final item = _nextReview(plan, order);
        if (item == null || !_putReview(plan, item, length, false)) break;
        reviews--;
      }
      reviews = 0;
    }

    if (!strategy.interleave) review();
    var floored = false;
    final skipped = <String>{};
    while (plan.blocks.length < limit) {
      final room = free();
      if (room < minPracticeBlock) break;
      final candidates = [
        for (final subject in order)
          if (!skipped.contains(subject) &&
              _open(plan, subject, order.length, daysToExam))
            subject,
      ];
      if (candidates.isEmpty) break;
      // O piso de contato não toma a vez da matéria pesada: ela vem primeiro.
      var subject = _neediest(plan, candidates);
      final waiting = floored ? null : _overdue(plan, candidates, daysToExam);
      final floor =
          waiting != null && (first != null || target[subject]! < _dominant);
      if (floor) {
        subject = waiting;
        floored = true;
      }
      // Quem nunca apareceu não tem "dias parada" para mostrar.
      final idle = floor && lastSeen[subject] != null
          ? _idle(plan.date, subject)
          : null;
      final pick = _pick(plan, subject, daysToExam, mix);
      final recall =
          short && first == null && _reviewItems(plan, subject).isNotEmpty;
      final space = recall ? room - minReviewBlock : room;
      final length = pick == null
          ? null
          : _length(
              pick,
              subject,
              room: space,
              more: limit - plan.blocks.length - 1,
              daysToExam: daysToExam,
              // Parada e leve: um bloco curto basta para o contato.
              short: floor && target[subject]! < _dominant,
              used: _minutesToday(plan, subject),
            );
      if (length == null ||
          !_putMain(plan, subject, pick!, length, daysToExam, idle)) {
        skipped.add(subject);
        continue;
      }
      first ??= subject;
      if (recall && plan.blocks.length < limit) {
        final item = _nextReview(plan, [subject]);
        if (item != null) _putReview(plan, item, minReviewBlock, false);
      }
      if (strategy.interleave) review();
    }
    if (strategy.interleave) review();
    // Sem espaço para estudo novo, a sobra ainda serve para uma revisão curta.
    if (first == null &&
        plan.blocks.length < limit &&
        free() >= minReviewBlock &&
        !plan.blocks.any((b) => _isRecall(b.activity))) {
      final item = _nextReview(plan, order);
      if (item != null) _putReview(plan, item, minReviewBlock, false);
    }
    _reportShort(plan, order, free());
    return first;
  }

  void _reportShort(_DayPlan plan, List<String> order, int free) {
    if (plan.blocks.isEmpty &&
        free > 0 &&
        free < minPracticeBlock &&
        order.any((s) => _topicsOf(s).isNotEmpty)) {
      plan.issue(CalendarIssueKind.insufficientTime, minutes: free);
    }
  }

  int _minutesToday(_DayPlan plan, String subject) => plan.blocks
      .where((b) => b.subjectKey == subject && !_isWholeExam(b))
      .fold(0, (sum, b) => sum + b.minutes);

  /// Se a matéria ainda pode receber estudo novo hoje.
  bool _open(_DayPlan plan, String subject, int subjects, int? daysToExam) {
    final today = plan.blocks.where(
      (b) =>
          b.subjectKey == subject && !_isWholeExam(b) && !_isRecall(b.activity),
    );
    final heavy = target[subject]! >= 0.3;
    final times = max(
      heavy ? 2 : 1,
      (maxActivities(plan.available) / subjects).ceil(),
    );
    if (today.length >= times) return false;
    if (maxSubjectPerDay - _minutesToday(plan, subject) < minPracticeBlock) {
      return false;
    }
    // Na reta final não vale abrir matéria fraca que quase não pontua.
    return !(daysToExam != null &&
        daysToExam <= finalStretchDays &&
        mastery[subject]! < 0.4 &&
        weight[subject]! < 0.8 / goal.levels.length &&
        inventory[subject]?.minimumCorrect == null);
  }

  int _idle(DateTime date, String subject) => date
      .difference(
        lastSeen[subject] ?? firstDay.subtract(const Duration(days: 1)),
      )
      .inDays;

  /// Piso de contato: a matéria parada há mais tempo que o limite.
  String? _overdue(_DayPlan plan, List<String> pool, int? daysToExam) {
    final floor = max(5, maxIdleDays(daysToExam));
    String? found;
    for (final subject in pool) {
      final idle = _idle(plan.date, subject);
      if (idle < floor || _minutesToday(plan, subject) > 0) continue;
      if (found == null || idle > _idle(plan.date, found)) found = subject;
    }
    return found;
  }

  /// A matéria mais atrás da própria fatia; empates seguem a ordem recebida.
  String _neediest(_DayPlan plan, List<String> pool) {
    final spent = {
      for (final key in goal.levels.keys)
        key: (minutesBySubject[key] ?? 0) + _minutesToday(plan, key),
    };
    final total = spent.values.fold(0, (a, b) => a + b);
    double lack(String s) =>
        target[s]! * (total + maxPracticeBlock) - spent[s]!;
    var best = pool.first;
    for (final subject in pool.skip(1)) {
      final difference = lack(subject) - lack(best);
      if (difference > 1e-9 ||
          difference.abs() <= 1e-9 && priority[subject]! > priority[best]!) {
        best = subject;
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- tópicos

  /// Tópicos da matéria na ordem de preferência: leitura e depois o que só
  /// existe no banco de questões.
  List<_Topic> _topicsOf(String subject) => _topicCache.putIfAbsent(
    subject,
    () {
      final reading =
          inventory[subject]?.topics[StudyActivity.theory] ?? const <String?>[];
      final practice =
          inventory[subject]?.topics[StudyActivity.questions] ??
          const <String?>[];
      final found = <String, _Topic>{};
      for (final name in reading) {
        found[_key(name)] ??= (key: _key(name), reading: name, practice: null);
      }
      for (final name in practice) {
        final key = _key(name);
        final same = found[key];
        found[key] = (
          key: key,
          // Leitura é autônoma: vale para qualquer tópico do banco.
          reading: same?.reading ?? (reading.isEmpty ? null : name),
          practice: name,
        );
      }
      // Leitura genérica (sem tópico) não soma quando há tópicos com nome.
      if (found.length > 1 && !practice.contains(null)) found.remove('');
      return found.values.toList();
    },
  );

  /// Ordem dos primeiros contatos conforme o nível declarado.
  List<StudyActivity> _steps(String subject, _Topic topic, int? daysToExam) {
    final reading =
        (inventory[subject]?.topics[StudyActivity.theory]?.isNotEmpty ??
            false) &&
        (daysToExam == null || daysToExam > 2);
    final practice =
        inventory[subject]?.topics[StudyActivity.questions]?.contains(
          topic.practice,
        ) ??
        false;
    final wanted = switch (goal.levels[subject]!) {
      SubjectLevel.never || SubjectLevel.hard => const [
        StudyActivity.theory,
        StudyActivity.questions,
      ],
      SubjectLevel.medium => const [
        StudyActivity.questions,
        StudyActivity.theory,
      ],
      SubjectLevel.easy => const [StudyActivity.questions],
    };
    final steps = [
      for (final step in wanted)
        if (step == StudyActivity.theory ? reading : practice) step,
    ];
    return steps.isEmpty && reading ? const [StudyActivity.theory] : steps;
  }

  bool _usedToday(_DayPlan plan, String subject, String key) =>
      plan.blocks.any((b) => b.subjectKey == subject && _key(b.topic) == key);

  /// Próximo estudo novo da matéria: termina o tópico em andamento, abre o
  /// próximo da lista ou volta ao visto há mais tempo.
  _Pick? _pick(
    _DayPlan plan,
    String subject,
    int? daysToExam,
    ActivityMix mix,
  ) {
    final all = _topicsOf(subject);
    final lastDays = daysToExam != null && daysToExam <= 2;
    final hard =
        goal.levels[subject] == SubjectLevel.never ||
        goal.levels[subject] == SubjectLevel.hard;
    _Pick? pick(_Topic topic, StudyActivity activity) {
      final name = activity == StudyActivity.theory
          ? topic.reading
          : topic.practice;
      final id = inventory[subject]?.contentKeys[(activity, name)];
      if (plan.content.contains((subject, activity, name, id))) return null;
      final read =
          contacts[(subject, topic.key)]?.done.contains(StudyActivity.theory) ??
          false;
      return (
        activity: activity,
        topic: name,
        fresh: activity == StudyActivity.theory && !read,
      );
    }

    final started = all.any((t) => contacts[(subject, t.key)] != null);
    _Pick? pending, untouched;
    var missing = 0;
    DateTime? oldest;
    for (final topic in all) {
      final contact = contacts[(subject, topic.key)];
      final used = _usedToday(plan, subject, topic.key);
      final steps = _steps(subject, topic, daysToExam);
      if (contact == null) {
        // Sem teoria na véspera, matéria difícil não abre tópico novo.
        // Perto da prova, tópico novo só para quem ainda não viu nada.
        if (steps.isEmpty || lastDays && (hard || started)) continue;
        missing++;
        if (!used) untouched ??= pick(topic, steps.first);
        continue;
      }
      final step = steps.where((s) => !contact.done.contains(s)).firstOrNull;
      if (step == null || used) continue;
      if (oldest == null || contact.last.isBefore(oldest)) {
        final found = pick(topic, step);
        if (found != null) (pending, oldest) = (found, contact.last);
      }
    }
    // A pressa adia a segunda leitura, nunca a prática do que já foi lido.
    final postpone =
        pending?.activity == StudyActivity.theory &&
        _pressed(subject, missing, plan.date);
    if (pending != null && (!postpone || untouched == null)) return pending;
    if (untouched != null) return untouched;

    final seen = [
      for (final topic in all)
        if (contacts[(subject, topic.key)] != null) topic,
    ];
    final other = [
      for (final topic in seen)
        if (!_usedToday(plan, subject, topic.key)) topic,
    ];
    // Com um só tópico, outra atividade sobre ele ainda serve.
    final pool = other.isNotEmpty ? other : seen;
    pool.sort(
      (a, b) => contacts[(subject, a.key)]!.last.compareTo(
        contacts[(subject, b.key)]!.last,
      ),
    );
    final total = theoryMinutes + questionMinutes;
    final preferred =
        mix.theory > 0 &&
            theoryMinutes * (mix.theory + mix.questions) < total * mix.theory
        ? StudyActivity.theory
        : StudyActivity.questions;
    for (final topic in pool) {
      final steps = _steps(subject, topic, daysToExam);
      for (final step in [
        if (steps.contains(preferred)) preferred,
        ...steps.where((s) => s != preferred),
      ]) {
        final found = pick(topic, step);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// Os tópicos das matérias de peso deveriam estar vistos até aqui.
  DateTime? get _finalStart => goal.examDate == null
      ? null
      : _civil(goal.examDate!).subtract(const Duration(days: finalStretchDays));

  bool _heavy(String subject) =>
      weight[subject]! >= 1 / goal.levels.length - 1e-9;

  /// Blocos de estudo que a matéria ainda deve receber entre duas datas.
  double _blocksBetween(String subject, DateTime from, DateTime to) =>
      target[subject]! *
      typicalWeek *
      max(0, to.difference(from).inDays) /
      7 /
      maxPracticeBlock;

  bool _pressed(String subject, int missing, DateTime date) {
    final deadline = _finalStart;
    return deadline != null &&
        missing > 0 &&
        _heavy(subject) &&
        missing * 2 > _blocksBetween(subject, date, deadline);
  }

  /// Avisa os tópicos de maior peso que não chegam antes da reta final.
  void reportCoverage(_DayPlan last, DateTime end) {
    final finalStart = _finalStart;
    if (finalStart == null) return;
    for (final subject in goal.levels.keys.where(_heavy)) {
      final missing = [
        for (final topic in _topicsOf(subject))
          if (topic.key.isNotEmpty && contacts[(subject, topic.key)] == null)
            topic,
      ];
      final fits = end.isBefore(finalStart)
          ? _blocksBetween(subject, end, finalStart).floor()
          : 0;
      for (final topic in missing.skip(fits)) {
        last.issue(
          CalendarIssueKind.uncoveredTopic,
          subject: subject,
          topic: topic.reading ?? topic.practice,
        );
      }
    }
  }

  /// Duração pelo tipo de atividade. Sobra pequena vira folga.
  int? _length(
    _Pick pick,
    String subject, {
    required int room,
    required int more,
    required int? daysToExam,
    required bool short,
    required int used,
  }) {
    final level = goal.levels[subject]!;
    final deep =
        pick.activity == StudyActivity.theory &&
        !short &&
        (daysToExam == null || daysToExam > 14) &&
        (pick.fresh ||
            level == SubjectLevel.never ||
            level == SubjectLevel.hard);
    var low = deep ? minDeepBlock : minPracticeBlock;
    var high = deep ? maxDeepBlock : maxPracticeBlock;
    if (short) high = minPracticeBlock;
    final available = _floor5(min(room, maxSubjectPerDay - used));
    if (available < low) {
      if (available < minPracticeBlock) return null;
      (low, high) = (minPracticeBlock, maxPracticeBlock);
    }
    var length = min(high, available);
    // Deixa espaço para mais uma atividade em vez de uma sobra inútil.
    if (more > 0 && _floor5(room) - length < minPracticeBlock) {
      final shorter = _floor5(room) - minPracticeBlock;
      if (shorter >= low) {
        length = min(length, shorter);
      } else if (deep && shorter >= minPracticeBlock) {
        length = min(maxPracticeBlock, shorter);
      }
    }
    return length;
  }

  bool _putMain(
    _DayPlan plan,
    String subject,
    _Pick pick,
    int length,
    int? daysToExam,
    int? idle,
  ) {
    final source = inventory[subject];
    return plan.place(
      (
        subject,
        pick.activity,
        pick.topic,
        source?.contentKeys[(pick.activity, pick.topic)],
      ),
      length,
      subjectReason(
        level: goal.levels[subject]!,
        mastery: mastery[subject]!,
        attempted: source?.attempted ?? 0,
        correct: source?.correct ?? 0,
        examShare: source?.examShare,
        estimated: source?.shareEstimated ?? false,
        eliminatory: source?.minimumCorrect != null,
        idleDays: idle,
        daysToExam: daysToExam,
      ),
    );
  }

  // --------------------------------------------------------------- revisões

  /// Revisões e cartões que já podem ser feitos hoje.
  List<_Review> _reviewItems(_DayPlan plan, String subject) {
    final source = inventory[subject];
    if (source == null) return const [];
    final found = <_Review>[];
    void add(
      StudyActivity activity,
      Iterable<String?> topics, {
      required bool studiedOnly,
    }) {
      for (final topic in topics) {
        final key = _key(topic);
        if (studiedOnly) {
          // Revisão nunca vem antes do primeiro estudo, nem no mesmo dia.
          final contact = contacts[(subject, key)];
          if (contact == null || !contact.last.isBefore(plan.date)) continue;
          final last = reviewed[(subject, activity, key)];
          if (last != null && plan.date.difference(last).inDays < 2) continue;
        }
        final id = source.contentKeys[(activity, topic)];
        if (_usedToday(plan, subject, key) ||
            plan.content.contains((subject, activity, topic, id)) ||
            found.any((r) => r.$2 == activity && r.$3 == topic)) {
          continue;
        }
        found.add((subject, activity, topic));
      }
    }

    // A revisão manual e o "só revisar" são pedidos do próprio aluno.
    add(
      StudyActivity.review,
      source.topics[StudyActivity.review] ?? const [],
      studiedOnly: false,
    );
    if (strategy.spacedReview) {
      add(
        StudyActivity.review,
        source.spacedReviewTopics,
        studiedOnly: !reviewOnly,
      );
    }
    if (strategy.spacedReview || reviewOnly) {
      add(
        StudyActivity.flashcards,
        source.topics[StudyActivity.flashcards] ?? const [],
        studiedOnly: !reviewOnly,
      );
    }
    return found;
  }

  /// Escolhe a matéria mais atrasada e, nela, o tipo menos usado e o tópico
  /// revisado há mais tempo.
  _Review? _nextReview(_DayPlan plan, List<String> order) {
    final items = {
      for (final subject in order) subject: _reviewItems(plan, subject),
    };
    final today = {
      for (final block in plan.blocks)
        if (_isRecall(block.activity)) block.subjectKey,
    };
    final any = [
      for (final subject in order)
        if (items[subject]!.isNotEmpty) subject,
    ];
    if (any.isEmpty) return null;
    final other = [
      for (final subject in any)
        if (!today.contains(subject)) subject,
    ];
    final pool = other.isNotEmpty ? other : any;
    final subject =
        _overdue(plan, pool, _daysToExam(plan.date)) ?? _neediest(plan, pool);
    final never = DateTime.utc(1);
    DateTime last(_Review item) =>
        reviewed[(subject, item.$2, _key(item.$3))] ?? never;
    int used(_Review item) =>
        (uses[(subject, item.$2)] ?? 0) +
        plan.blocks
            .where((b) => b.subjectKey == subject && b.activity == item.$2)
            .length;
    final choices = items[subject]!.indexed.toList()
      ..sort((a, b) {
        var order = used(a.$2).compareTo(used(b.$2));
        if (order == 0) order = last(a.$2).compareTo(last(b.$2));
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    return choices.first.$2;
  }

  bool _putReview(_DayPlan plan, _Review item, int minutes, bool eve) {
    final (subject, activity, topic) = item;
    return plan.place(
      (
        subject,
        activity,
        topic,
        inventory[subject]?.contentKeys[(activity, topic)],
      ),
      minutes,
      eve
          ? examEveReason
          : activity == StudyActivity.flashcards
          ? flashcardReason
          : reviewReason,
    );
  }

  void _reportMissing(_DayPlan plan, String subject, int remaining) {
    final source = inventory[subject];
    if (!reviewOnly &&
        (source?.topics[StudyActivity.questions]?.isEmpty ?? true)) {
      plan.issue(
        CalendarIssueKind.missingContent,
        subject: subject,
        activity: StudyActivity.questions,
      );
      if (source?.topics[StudyActivity.theory]?.isEmpty ?? true) {
        plan.issue(
          CalendarIssueKind.missingContent,
          subject: subject,
          activity: StudyActivity.theory,
        );
      }
    }
    final hasContent =
        (source?.topics[StudyActivity.review]?.isNotEmpty ?? false) ||
        strategy.spacedReview &&
            (source?.spacedReviewTopics.isNotEmpty ?? false) ||
        (strategy.spacedReview || reviewOnly) &&
            (source?.topics[StudyActivity.flashcards]?.isNotEmpty ?? false);
    if (!hasContent) {
      plan.issue(
        CalendarIssueKind.missingContent,
        subject: subject,
        activity: StudyActivity.review,
        minutes: reviewOnly ? remaining : null,
      );
    }
  }
}
