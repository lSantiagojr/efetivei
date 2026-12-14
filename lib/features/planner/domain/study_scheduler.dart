part of 'study_calendar.dart';

/// Tópico de uma matéria nos dois acervos: o nome pode mudar entre leitura e
/// questões, a chave sem acentos não.
typedef _Topic = ({String key, String? reading, String? practice});

/// Contatos de estudo novo (leitura ou questões) com um tópico. [first] é nulo
/// quando o tópico veio do banco; [retaken] e [spaced] marcam as retomadas
/// ativas feitas depois do primeiro contato.
typedef _Contact = ({
  Set<StudyActivity> done,
  DateTime? first,
  DateTime last,
  bool retaken,
  bool spaced,
});

typedef _Pick = ({
  StudyActivity activity,
  String? topic,
  bool fresh,
  String? reason,
});
typedef _Review = (String subject, StudyActivity activity, String? topic);

/// Retomada devida: [stage] 1 nos primeiros dias, 2 cerca de uma semana depois.
typedef _Retake = ({
  String subject,
  _Topic topic,
  int stage,
  int age,
  DateTime deadline,
});

/// Atividade escolhida para o dia, ainda sem duração final.
final class _Item {
  _Item(
    this.content,
    this.reason, {
    required this.low,
    required this.preferred,
    required this.high,
  }) : minutes = low;

  final _Content content;
  final String reason;
  final int low, preferred, high;
  int minutes;

  String get subject => content.$1;
  StudyActivity get activity => content.$2;
  String? get topic => content.$3;
  bool get recall => _isRecall(activity);
}

const _sevenDays = Duration(days: 7);

/// Fatia a partir da qual a matéria não cede o lugar ao piso de contato.
const _dominant = 0.35;

/// Quanto para trás o tempo de cada matéria conta para escolher a próxima.
const _recentWindow = Duration(days: 21);

/// Abaixo disso o dia comporta uma matéria só.
const _shortDayLimit = 50;

/// Quanto um dia longo deve conseguir preencher antes de gastar as vagas só
/// com retomadas.
const _longDayFill = 210;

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
    this.availableOn,
    Iterable<StudyCalendarBlock> history,
  ) {
    for (final entry in goal.levels.entries) {
      final source = inventory[entry.key];
      for (final topic in source?.studiedTopics ?? const <String>[]) {
        contacts[(entry.key, _key(topic))] = (
          done: {StudyActivity.questions},
          first: null,
          last: DateTime.utc(1),
          retaken: true,
          spaced: true,
        );
      }
    }
    final past = history.toList()..sort((a, b) => a.date.compareTo(b.date));
    firstDay = past.isEmpty ? start : past.first.date;
    final exam = goal.examDate;
    preparation = exam == null
        ? null
        : _civil(exam).difference(firstDay).inDays;
    regime = regimeFor(preparation);
    _weigh();
    final recent = start.subtract(_recentWindow);
    for (final block in past) {
      record(block.date, [block], counted: !block.date.isBefore(recent));
    }
    _steady(past);
  }

  /// Dias da primeira semana até a prova; nulo sem data.
  late final int? preparation;
  late final StudyRegime regime;
  late final Map<String, SubjectInfo> info;
  bool get emergency => regime == StudyRegime.emergency;

  final Goal goal;
  final StudyStrategy strategy;
  final Map<String, StudyInventory> inventory;
  final bool reviewOnly;
  final DateTime start;

  /// Minutos de estudo de uma semana normal do aluno.
  final int typicalWeek;

  /// Minutos que o aluno tem numa data, já descontando pausas e a prova.
  final int Function(DateTime) availableOn;

  /// Atividades escolhidas para o dia em montagem.
  final _draft = <_Item>[];

  /// Contatos de matéria parada: a busca local não os troca.
  final floored = <(DateTime, _Content)>{};
  late DateTime _today;

  final mastery = <String, double>{};
  final weight = <String, double>{};
  final priority = <String, double>{};

  /// Fatia do tempo de estudo que cada matéria deve receber.
  late Map<String, double> target;

  final lastSeen = <String, DateTime>{};
  final minutesBySubject = <String, int>{};
  final contacts = <(String, String), _Contact>{};
  final reviewed = <(String, StudyActivity, String), DateTime>{};
  final uses = <(String, StudyActivity), int>{};
  final _topicCache = <String, List<_Topic>>{};
  late final DateTime firstDay;
  int theoryMinutes = 0, questionMinutes = 0;

  DateTime? lastFullMock, lastMock, lastCorrection, lastRetry;
  DateTime? lastEssay, lastRewrite;
  String? lastTheme;

  /// Quando cada tema de redação foi usado pela última vez.
  final themeUsed = <String, DateTime>{};

  // Decidido para a janela em [planSpecials].
  DateTime? mockDate, essayDate;
  int mockMinutes = 0;
  bool diagnostic = false, rewriteDue = false;
  String? mockId;
  CalendarIssueKind? mockProblem, essayProblem;
  int? mockNeeds;

  /// A camada semanal: peso, domínio e risco viram a fatia de cada matéria.
  void _weigh() {
    info = subjectInfo(goal, inventory);
    for (final MapEntry(:key, value: subject) in info.entries) {
      weight[key] = subject.weight;
      mastery[key] = subject.mastery;
      priority[key] = subject.value;
    }
    final from = _finalStart;
    target = weeklyShares(
      info,
      subjectMinutes(typicalWeek, essay: goal.essay == true),
      emergency: emergency,
      closing: from != null && !start.isBefore(from),
    );
  }

  /// Com desempenho registrado, a divisão muda aos poucos em relação ao que a
  /// semana anterior realmente teve.
  void _steady(List<StudyCalendarBlock> past) {
    if (!inventory.values.any((source) => source.attempted > 0)) return;
    final from = start.subtract(_sevenDays);
    final spent = <String, int>{};
    for (final block in past) {
      if (block.date.isBefore(from) || _isWholeExam(block)) continue;
      if (!goal.levels.containsKey(block.subjectKey)) continue;
      spent.update(
        block.subjectKey,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
    }
    final total = spent.values.fold(0, (a, b) => a + b);
    if (total == 0) return;
    target = limitShift(target, {
      for (final entry in spent.entries) entry.key: entry.value / total,
    });
    // O atraso acumulado faria a semana saltar mais do que o limite, então ele
    // é perdoado; o excesso continua contando.
    for (final key in goal.levels.keys) {
      minutesBySubject[key] = max(
        spent[key] ?? 0,
        (target[key]! * total).round(),
      );
    }
  }

  int? _daysToExam(DateTime date) => goal.examDate == null
      ? null
      : _civil(goal.examDate!).difference(date).inDays;

  // ---------------------------------------------------------------- memória

  /// [counted] falso guarda só a memória, sem pesar nas fatias recentes.
  void record(
    DateTime date,
    List<StudyCalendarBlock> blocks, {
    bool counted = true,
  }) {
    for (final block in blocks) {
      final subject = block.subjectKey;
      uses.update((subject, block.activity), (n) => n + 1, ifAbsent: () => 1);
      if (block.activity == StudyActivity.mockExam) {
        lastMock = _latest(lastMock, date);
        if (block.topic != diagnosticTopic && block.topic != miniMockTopic) {
          lastFullMock = _latest(lastFullMock, date);
        }
      } else if (block.activity == StudyActivity.essay) {
        if (block.minutes <= maxPracticeBlock) {
          lastRewrite = _latest(lastRewrite, date);
        } else {
          lastEssay = _latest(lastEssay, date);
          if (block.topic case final theme?) {
            lastTheme = theme;
            themeUsed[theme] = date;
          }
        }
      } else if (subject == wholeExamKey) {
        if (block.topic == mockRetryTopic) {
          lastRetry = _latest(lastRetry, date);
        } else {
          lastCorrection = _latest(lastCorrection, date);
        }
      }
      if (_isWholeExam(block)) continue;
      final key = (subject, _key(block.topic));
      final seen = contacts[key];
      // Ler de novo não é retomada: é preciso puxar da memória.
      final age =
          seen?.first == null ||
              block.activity == StudyActivity.theory ||
              block.activity == StudyActivity.freeStudy
          ? 0
          : date.difference(seen!.first!).inDays;
      if (age > 0) {
        contacts[key] = (
          done: seen!.done,
          first: seen.first,
          last: seen.last,
          retaken: true,
          spaced: seen.spaced || age >= spacedRetakeStart,
        );
      }
      if (block.activity == StudyActivity.theory ||
          block.activity == StudyActivity.questions) {
        final current = contacts[key];
        contacts[key] = (
          done: {...?current?.done, block.activity},
          first: current == null ? date : current.first,
          last: date,
          retaken: current?.retaken ?? false,
          spaced: current?.spaced ?? false,
        );
        if (!counted) {
        } else if (block.activity == StudyActivity.theory) {
          theoryMinutes += block.minutes;
        } else {
          questionMinutes += block.minutes;
        }
      } else if (_isRecall(block.activity)) {
        reviewed[(subject, block.activity, key.$2)] = date;
      }
      lastSeen[subject] = date;
      if (counted) {
        minutesBySubject.update(
          subject,
          (value) => value + block.minutes,
          ifAbsent: () => block.minutes,
        );
      }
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
    // No começo do ciclo longo a redação é quinzenal; na emergência, uma só.
    final slow =
        regime == StudyRegime.long &&
        start.difference(firstDay).inDays < slowEssayDays;
    final since = slow
        ? end.subtract(Duration(days: regimeRules[regime]!.essaySpacing))
        : weekAgo;
    final done =
        reserved.any(
          (b) =>
              b.activity == StudyActivity.essay && b.minutes > maxPracticeBlock,
        ) ||
        (lastEssay != null && !lastEssay!.isBefore(since)) ||
        emergency && (lastEssay != null || preparation! < emergencyEssayDays);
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
    if (emergency) return _planMiniMock(open, full);
    final left = _daysToExam(open.first.$1);
    final rules = regimeRules[regime]!;
    final spacing = rules.mockSpacing!;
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
      if (left != null && (left < 7 || (left - 7) % spacing >= 7)) {
        return false;
      }
      return date.difference(firstDay).inDays >= rules.mockFrom &&
          (lastFullMock == null ||
              date.difference(lastFullMock!).inDays >= spacing) &&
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

  /// Um só, curto, e com pelo menos três dias para corrigir e aproveitar.
  void _planMiniMock(List<(DateTime, int)> open, int full) {
    if (lastMock != null || preparation! < miniMockMinDays) return;
    for (final (date, available) in open) {
      final length = _floor5(
        min(min(maxMiniMock, full), studyBudget(available)),
      );
      if (length >= minMiniMock && (_daysToExam(date) ?? 0) >= 3) {
        mockDate = date;
        mockMinutes = length;
        return;
      }
    }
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
    final limit = dayRules(plan.available).activities;
    int free() => max(0, min(budget - plan.usedMinutes, plan.largestGap));

    if (date == mockDate &&
        plan.usedMinutes + mockMinutes <= maxDailyStudy &&
        plan.blocks.length < limit) {
      final placed = plan.place(
        (
          wholeExamKey,
          StudyActivity.mockExam,
          diagnostic
              ? diagnosticTopic
              : emergency
              ? miniMockTopic
              : null,
          mockId,
        ),
        mockMinutes,
        diagnostic
            ? diagnosticReason
            : emergency
            ? miniMockReason
            : mockExamReason,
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
    // Em outro dia, de dois a quatro dias depois: refazer o que errou.
    final since = lastFullMock == null
        ? 0
        : date.difference(lastFullMock!).inDays;
    if (!pending &&
        since >= 2 &&
        since <= 4 &&
        (lastRetry == null || lastRetry!.isBefore(lastFullMock!)) &&
        plan.blocks.length < limit) {
      final length = _floor5(min(maxCorrectionBlock, free()));
      if (length >= minRetryBlock) {
        plan.place(
          (wholeExamKey, StudyActivity.review, mockRetryTopic, null),
          length,
          mockRetryReason,
        );
      }
    }

    if (goal.essay != true) return;
    final themes = _themes();
    if (themes.isEmpty) return;
    // A reescrita espera um dia sem a correção do simulado.
    if (rewriteDue &&
        !pending &&
        plan.blocks.length < limit &&
        free() >= minCorrectionBlock &&
        (_daysToExam(date) ?? 99) > 1 &&
        plan.place(
          (wholeExamKey, StudyActivity.essay, lastTheme ?? themes.first, null),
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
    // Tema inédito enquanto houver; depois, o usado há mais tempo.
    final unused = [
      for (final theme in themes)
        if (!themeUsed.containsKey(theme)) theme,
    ];
    final theme =
        unused.firstOrNull ??
        themes.reduce((a, b) => themeUsed[b]!.isBefore(themeUsed[a]!) ? b : a);
    final left = _daysToExam(date);
    if (unused.length < (left == null ? 1 : left ~/ 7 + 1)) {
      plan.issue(
        CalendarIssueKind.fewEssayThemes,
        activity: StudyActivity.essay,
      );
    }
    if (length < minDeepBlock ||
        !plan.place(
          (wholeExamKey, StudyActivity.essay, theme, null),
          length,
          share == null
              ? essayReason
              : 'Redação vale ${shareText(share, estimated: false)}: '
                    '$essayRubric',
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
    _today = plan.date;
    final daysToExam = _daysToExam(plan.date);
    final eve = daysToExam != null && daysToExam <= 1;
    final budget = studyBudget(plan.available);
    final limit = dayRules(plan.available).activities;

    for (final subject in order) {
      _reportMissing(plan, subject, max(0, budget - plan.usedMinutes));
    }
    if (!reviewOnly && !eve) _placeSpecials(plan);

    int free() => max(0, min(budget - plan.usedMinutes, plan.largestGap));
    if (reviewOnly || eve) {
      String? first;
      var spent = 0;
      // O que foi visto há pouco e ainda não voltou tem a vez.
      final waiting = reviewOnly || !strategy.spacedReview
          ? <_Retake>[]
          : _retakes(plan, order);
      while (plan.blocks.length < limit) {
        final room = eve ? min(free(), maxExamEveStudy - spent) : free();
        final length = _floor5(min(maxReviewBlock, room));
        if (length < minReviewBlock) break;
        final item = _nextRecall(plan, waiting) ?? _nextReview(plan, order);
        if (item == null || !_putReview(plan, item, length, eve)) break;
        spent += length;
        first ??= item.$1;
      }
      _reportShort(plan, order, free());
      return first;
    }

    _choose(plan, order, free(), limit - plan.blocks.length);
    _size(plan, free());
    final mains = _draft.where((item) => !item.recall).toList();
    final recalls = _draft.where((item) => item.recall).toList();
    // Intercalando, a revisão entra depois do primeiro bloco; sem intercalar,
    // abre o dia. Em dia curto ela sempre vem depois da matéria.
    final ordered = strategy.interleave || _isShort(budget)
        ? [...mains.take(1), ...recalls, ...mains.skip(1)]
        : [...recalls, ...mains];
    _draft.clear();
    for (final item in ordered) {
      var length = min(item.minutes, _floor5(free()));
      // Reservas partem o dia: o bloco encolhe até o mínimo do tipo.
      while (length >= item.low &&
          !plan.place(item.content, length, item.reason)) {
        length -= 5;
      }
    }
    _reportShort(plan, order, free());
    return mains.firstOrNull?.subject;
  }

  void _reportShort(_DayPlan plan, List<String> order, int free) {
    if (plan.blocks.isEmpty &&
        free > 0 &&
        free < minPracticeBlock &&
        order.any((s) => _topicsOf(s).isNotEmpty)) {
      plan.issue(CalendarIssueKind.insufficientTime, minutes: free);
    }
  }

  bool _isShort(int budget) =>
      budget >= minPracticeBlock + minReviewBlock && budget < _shortDayLimit;

  int _draftLow() => _draft.fold(0, (sum, item) => sum + item.low);
  int _draftPreferred() => _draft.fold(0, (sum, item) => sum + item.preferred);
  int _draftHigh() => _draft.fold(0, (sum, item) => sum + item.high);

  bool _add(_Item item, int room, int slots) {
    if (_draft.length >= slots ||
        _draftLow() + item.low > room ||
        _draft.any((other) => other.content == item.content)) {
      return false;
    }
    _draft.add(item);
    return true;
  }

  /// Parte dos mínimos e estica em passos de 5: primeiro até a duração usual,
  /// depois até o teto do tipo, para não sobrar tempo.
  void _size(_DayPlan plan, int room) {
    int total(String subject) =>
        plan.blocks
            .where((b) => b.subjectKey == subject && !_isWholeExam(b))
            .fold<int>(0, (sum, b) => sum + b.minutes) +
        _draft
            .where((item) => item.subject == subject)
            .fold<int>(0, (sum, item) => sum + item.minutes);
    var left = room - _draftLow();
    for (final limit in [(_Item i) => i.preferred, (_Item i) => i.high]) {
      var grew = true;
      while (grew && left >= 5) {
        grew = false;
        for (final item in _draft) {
          if (left >= 5 &&
              item.minutes + 5 <= limit(item) &&
              total(item.subject) + 5 <= maxSubjectPerDay) {
            item.minutes += 5;
            left -= 5;
            grew = true;
          }
        }
      }
    }
  }

  /// Monta o dia em [_draft]: retomadas devidas, estudo pela fatia e revisão.
  void _choose(_DayPlan plan, List<String> order, int room, int slots) {
    if (slots <= 0 || room < minReviewBlock) return;
    final date = plan.date;
    final daysToExam = _daysToExam(date);
    final budget = studyBudget(plan.available);
    final late = daysToExam != null && daysToExam <= finalStretchDays;
    final mix = targetMix(
      regime,
      closing: _finalStart != null && !date.isBefore(_finalStart!),
      focus: strategy.focus,
    );
    final short = _isShort(budget);
    // Em até 45 min cabe uma atividade, além de uma revisão curta.
    final mainLimit = plan.available <= 45
        ? 1 - min(1, plan.blocks.length)
        : short
        ? 1
        : max(1, (room + 39) ~/ 40);
    int mains() => _draft.where((item) => !item.recall).length;

    final starved = short && _overdue(plan, order, daysToExam) != null;
    final recallLimit = daysToExam != null && daysToExam <= 14 || budget >= 150
        ? 2
        : 1;
    final later = <_Item>[];
    void retake(_Retake due) {
      final item = _retakeItem(plan, due, daysToExam);
      if (item == null || (!item.recall && mains() >= mainLimit)) return;
      if (maxSubjectPerDay - _minutesToday(plan, due.subject) < item.low) {
        return;
      }
      // No dia curto cabe uma matéria só.
      if (short && _draft.any((other) => other.subject != item.subject)) {
        return;
      }
      // A última vaga não vai para uma revisão curta se ainda cabe estudo. A
      // segunda revisão, ou a de um dia que um bloco especial já ocupa, também
      // espera quando as vagas restantes não dariam para usar o tempo.
      final crowding =
          _draft.length == slots - 1 &&
              mains() == 0 &&
              room - _draftLow() - item.low >= minPracticeBlock ||
          (plan.blocks.isNotEmpty ||
                  !emergency && _draft.any((other) => other.recall)) &&
              _draftHigh() +
                      item.high +
                      (slots - _draft.length - 1) * maxPracticeBlock <
                  room * .75;
      // Nas duas últimas semanas revisar vale mais que preencher o dia.
      if (!short &&
          item.recall &&
          (crowding ||
              _draft.where((other) => other.recall).length >= recallLimit)) {
        later.add(item);
        return;
      }
      // Em dia longo, deixa vaga para blocos grandes: só questões não enchem.
      final reachable =
          _draftHigh() + item.high + (slots - _draft.length - 1) * maxDeepBlock;
      if (!short && !item.recall && reachable < min(room, _longDayFill)) {
        later.add(item);
        return;
      }
      _add(item, room, slots);
    }

    // Primeiro o que vence hoje; o que ainda pode esperar vem depois da
    // matéria que decide a nota.
    final waiting = <_Retake>[];
    for (final found in _retakes(plan, order)) {
      if (starved &&
          (found.stage != 1 || !found.deadline.isAtSameMomentAs(date))) {
        continue;
      }
      final low = mastery[found.subject]! < lowMastery;
      // Em dia curto, voltar no dia seguinte repetiria a matéria sem folga.
      // Na matéria que decide a nota a segunda volta vale desde o quinto dia.
      final due = found.stage == 1
          ? !short || low || found.age >= 2 || !found.deadline.isAfter(date)
          : _core(found.subject) ||
                !found.deadline.isAfter(date.add(const Duration(days: 1))) &&
                    !_ahead(plan, found.subject);
      if (!due) continue;
      if (short ||
          found.stage == 1 &&
              (_core(found.subject) || _lastChance(date, found.deadline))) {
        retake(found);
      } else {
        waiting.add(found);
      }
    }
    if (!short) {
      for (final subject in order) {
        if (!_core(subject) || _ahead(plan, subject) && !_behind(subject)) {
          continue;
        }
        // Atrasada, uma revisão curta dela não ocupa a vez do tópico novo.
        if (_draft.any(
          (item) =>
              item.subject == subject && (!item.recall || !_behind(subject)),
        )) {
          continue;
        }
        final pick = _pick(
          plan,
          subject,
          daysToExam,
          mix,
          long: _needsReading(slots, room),
        );
        final item = pick == null
            ? null
            : _mainItem(
                plan,
                subject,
                pick,
                room: room - _draftLow(),
                daysToExam: daysToExam,
                short: false,
                idle: null,
              );
        if (item != null) _add(item, room, slots);
      }
    }
    waiting.forEach(retake);

    final wantedReviews = !short && late && budget >= 100 ? 2 : 1;
    // A retomada por revisão ou cartões já é a revisão do dia.
    var reviews = _draft.where((item) => item.recall).length;
    bool review([List<String>? only]) {
      final found = _nextReview(plan, only ?? order);
      if (found == null) return false;
      final (subject, activity, topic) = found;
      final item = _Item(
        (
          subject,
          activity,
          topic,
          inventory[subject]?.contentKeys[(activity, topic)],
        ),
        activity == StudyActivity.flashcards ? flashcardReason : reviewReason,
        low: minReviewBlock,
        preferred: late || budget >= 150 ? maxReviewBlock : minReviewBlock,
        high: maxReviewBlock,
      );
      if (!_add(item, room, slots)) return false;
      reviews++;
      return true;
    }

    var hasFloor = false, repeating = false;
    var extra = 0;
    final skipped = <String>{};
    while (_draft.length < slots && mains() < mainLimit) {
      // A última vaga é da revisão quando o dia fecha mesmo com ela.
      if (!short &&
          reviews < wantedReviews &&
          mains() > 0 &&
          (_draft.length == slots - 1 ||
              _draftPreferred() >= room - maxReviewBlock) &&
          _draftHigh() + maxReviewBlock >= room &&
          review()) {
        continue;
      }
      final open = room - _draftLow();
      if (open < minPracticeBlock) break;
      // No dia curto, a retomada escolhe a matéria do dia.
      final owner = short ? _draft.firstOrNull?.subject : null;
      final candidates = [
        for (final subject in order)
          if (!skipped.contains(subject) &&
              (owner == null || subject == owner) &&
              _open(plan, subject, order.length, daysToExam, extra))
            subject,
      ];
      if (candidates.isEmpty) {
        // Antes de deixar o dia vazio, vale voltar a um tópico já visto.
        if (!short && !repeating && _draftHigh() < room) {
          repeating = true;
          skipped.clear();
          continue;
        }
        // Dia longo com poucas matérias abertas: mais uma volta em cada uma.
        if (short || extra >= 2 || _draftHigh() >= room) break;
        extra++;
        skipped.clear();
        continue;
      }
      // O piso de contato não toma a vez da matéria pesada: ela vem primeiro.
      var subject = _neediest(plan, candidates);
      final waiting = hasFloor ? null : _overdue(plan, candidates, daysToExam);
      final floor =
          waiting != null && (mains() > 0 || target[subject]! < _dominant);
      if (floor) subject = waiting;
      // Quem nunca apareceu não tem "dias parada" para mostrar.
      final idle = floor && lastSeen[subject] != null
          ? _idle(date, subject)
          : null;
      // Dia longo que só com questões não enche pede leitura.
      final pick = _pick(
        plan,
        subject,
        daysToExam,
        mix,
        // Matéria parada precisa do contato, mesmo que repita um tópico.
        repeat: floor || repeating,
        long: _needsReading(slots, room),
      );
      final keep =
          short && _draft.isEmpty && _reviewItems(plan, subject).isNotEmpty;
      final item = pick == null
          ? null
          : _mainItem(
              plan,
              subject,
              pick,
              room: keep ? open - minReviewBlock : open,
              daysToExam: daysToExam,
              // Parada e leve: um bloco curto basta para o contato.
              short: short || floor && target[subject]! < _dominant,
              idle: idle,
            );
      if (item == null || !_add(item, room, slots)) {
        skipped.add(subject);
        continue;
      }
      if (floor) {
        hasFloor = true;
        floored.add((date, item.content));
      }
    }

    if (short) {
      // A revisão do dia curto é da própria matéria estudada.
      final owner = _draft.firstOrNull?.subject;
      if (!_draft.any((item) => item.recall)) {
        review(owner == null ? null : [owner]);
      }
      return;
    }
    for (final item in later) {
      _add(item, room, slots);
    }
    // O que ainda sobra vira revisão curta.
    while (reviews < 1 || _draftHigh() < room) {
      if (!review()) break;
    }
  }

  /// Só com questões o dia não enche.
  bool _needsReading(int slots, int room) =>
      _draftHigh() + (slots - _draft.length) * maxPracticeBlock <
      min(room, _longDayFill);

  bool _started(String subject) =>
      _topicsOf(subject).any((topic) => contacts[(subject, topic.key)] != null);

  /// Se não há outro dia de estudo até o prazo.
  bool _lastChance(DateTime date, DateTime deadline) {
    var day = date.add(const Duration(days: 1));
    while (!day.isAfter(deadline)) {
      if (_slotsOn(day) > 0) return false;
      day = day.add(const Duration(days: 1));
    }
    return true;
  }

  bool _hasUnseen(String subject) => _topicsOf(subject).any(
    (topic) => topic.key.isNotEmpty && contacts[(subject, topic.key)] == null,
  );

  /// Matéria que decide a nota com tópicos demais para os dias de estudo que
  /// restam até a reta final dela.
  bool _behind(String subject) {
    final from = _finalStart;
    if (from == null || !_core(subject) || !_today.isBefore(from)) return false;
    final unseen = _topicsOf(subject)
        .where((t) => t.key.isNotEmpty && contacts[(subject, t.key)] == null)
        .length;
    var days = 0;
    for (
      var day = _today;
      day.isBefore(from);
      day = day.add(const Duration(days: 1))
    ) {
      if (availableOn(day) > 0) days++;
    }
    return unseen * 2 >= days;
  }

  /// Se a matéria já passou da própria fatia.
  bool _ahead(_DayPlan plan, String subject) {
    final total = goal.levels.keys.fold(
      0,
      (sum, key) =>
          sum + (minutesBySubject[key] ?? 0) + _minutesToday(plan, key),
    );
    return (minutesBySubject[subject] ?? 0) + _minutesToday(plan, subject) >
        target[subject]! * total + maxPracticeBlock;
  }

  // -------------------------------------------------------------- retomadas

  bool _retakeDue(_Contact contact, DateTime date) {
    final first = contact.first;
    if (first == null) return true;
    final age = date.difference(first).inDays;
    return age < spacedRetakeStart
        ? !contact.retaken
        : age <= spacedRetakeDeadline && !contact.spaced;
  }

  /// Retomadas que podem ser feitas hoje, da mais urgente para a menos.
  List<_Retake> _retakes(_DayPlan plan, List<String> order) {
    final found = <_Retake>[];
    for (final subject in order) {
      final low = mastery[subject]! < lowMastery;
      for (final topic in _topicsOf(subject)) {
        final contact = contacts[(subject, topic.key)];
        final first = contact?.first;
        if (first == null || _usedToday(plan, subject, topic.key)) continue;
        final age = plan.date.difference(first).inDays;
        final int stage, deadline;
        if (age >= 1 && age < spacedRetakeStart && !contact!.retaken) {
          (stage, deadline) = (1, low ? lowRetakeDeadline : retakeDeadline);
        } else if (age >= spacedRetakeStart &&
            age <= spacedRetakeDeadline &&
            !contact!.spaced) {
          (stage, deadline) = (
            2,
            low || _core(subject)
                ? coreSpacedRetakeDeadline
                : spacedRetakeDeadline,
          );
        } else {
          continue;
        }
        found.add((
          subject: subject,
          topic: topic,
          stage: stage,
          age: age,
          deadline: first.add(Duration(days: deadline)),
        ));
      }
    }
    final indexed = found.indexed.toList()
      ..sort((a, b) {
        var result = a.$2.stage.compareTo(b.$2.stage);
        if (result == 0) result = a.$2.deadline.compareTo(b.$2.deadline);
        if (result == 0) {
          result = priority[b.$2.subject]!.compareTo(priority[a.$2.subject]!);
        }
        return result == 0 ? a.$1.compareTo(b.$1) : result;
      });
    return [for (final entry in indexed) entry.$2];
  }

  /// A primeira volta é com questões (sem elas, cartões ou revisão). A segunda
  /// é de memória, assim como a primeira de quem já passou da fatia
  /// ([brief]); sem revisões ligadas, só a matéria de peso repete questões.
  _Content? _retakeContent(_Retake retake, {bool brief = false}) {
    final subject = retake.subject, topic = retake.topic;
    final source = inventory[subject];
    if (source == null) return null;
    final practice = source.topics[StudyActivity.questions] ?? const [];
    final hasPractice = practice.any((value) => _key(value) == topic.key);
    final StudyActivity activity;
    final String? name;
    if (strategy.spacedReview && (retake.stage == 2 || brief || !hasPractice)) {
      final cards = source.topics[StudyActivity.flashcards] ?? const [];
      final card = cards.indexWhere((value) => _key(value) == topic.key);
      (activity, name) = card < 0
          ? (StudyActivity.review, topic.reading ?? topic.practice)
          : (StudyActivity.flashcards, cards[card]);
    } else if (hasPractice && (retake.stage == 1 || _core(subject))) {
      (activity, name) = (StudyActivity.questions, topic.practice);
    } else {
      return null;
    }
    return (subject, activity, name, _contentId(subject, activity, name));
  }

  /// Revisão de um tópico sem erros abre a mesma matéria das questões.
  String? _contentId(String subject, StudyActivity activity, String? name) {
    final keys = inventory[subject]?.contentKeys;
    final own = keys?[(activity, name)];
    if (own != null || !_isRecall(activity)) return own;
    return keys?[(StudyActivity.questions, name)];
  }

  /// Na véspera a retomada é só de memória: revisão ou cartões.
  _Review? _nextRecall(_DayPlan plan, List<_Retake> waiting) {
    for (final retake in waiting) {
      if (_usedToday(plan, retake.subject, retake.topic.key)) continue;
      final content = _retakeContent(retake);
      if (content == null) continue;
      final (subject, activity, topic, _) = content;
      return (
        subject,
        _isRecall(activity) ? activity : StudyActivity.review,
        topic,
      );
    }
    return null;
  }

  _Item? _retakeItem(_DayPlan plan, _Retake retake, int? daysToExam) {
    final content = _retakeContent(
      retake,
      // Só com três vagas livres e uma vez por dia: senão o dia fica vazio.
      brief:
          dayRules(plan.available).activities - plan.blocks.length >= 3 &&
          _core(retake.subject) &&
          _ahead(plan, retake.subject) &&
          !_draft.any((item) => item.recall),
    );
    if (content == null) return null;
    final (subject, activity, _, _) = content;
    if (_isRecall(activity)) {
      return _Item(
        content,
        activity == StudyActivity.flashcards ? flashcardReason : reviewReason,
        low: minReviewBlock,
        preferred: maxReviewBlock,
        high: maxReviewBlock,
      );
    }
    final share = inventory[subject]?.examShare;
    final estimated = inventory[subject]?.shareEstimated ?? false;
    return _Item(
      content,
      daysToExam != null && daysToExam <= 2
          ? lastDaysReason
          : _inFinal(subject)
          ? coreFinalReason(examShare: share, estimated: estimated)
          : retakeReason(
              days: retake.age,
              examShare: share,
              estimated: estimated,
            ),
      low: minPracticeBlock,
      // Matéria leve retoma em bloco curto e deixa o tempo para quem pesa.
      preferred: _core(subject) ? maxPracticeBlock : minPracticeBlock,
      high: maxPracticeFor(plan.available),
    );
  }

  /// Se ainda há onde retomar, no prazo, um tópico aberto hoje, sem tirar a vez
  /// das retomadas já pendentes.
  bool _canOpen(_DayPlan plan, String subject) {
    // Sem revisões ligadas, só tópico com questões pode ser retomado.
    bool retakable(String subject) =>
        strategy.spacedReview ||
        (inventory[subject]?.topics[StudyActivity.questions]?.isNotEmpty ??
            false);
    if (!retakable(subject)) return true;
    final date = plan.date;
    // O prazo mais curto ordena a fila, mas não impede de abrir o tópico.
    DateTime dueFrom(DateTime first) =>
        first.add(const Duration(days: retakeDeadline));
    final due = [dueFrom(date)];
    for (final MapEntry(key: (other, topic), value: contact)
        in contacts.entries) {
      final first = contact.first;
      if (first == null ||
          contact.retaken ||
          !mastery.containsKey(other) ||
          !retakable(other) ||
          // Quem decide a nota retoma primeiro: a fila leve não o trava.
          _core(subject) && !_core(other)) {
        continue;
      }
      final deadline = dueFrom(first);
      if (deadline.isAfter(date) &&
          !_usedToday(plan, other, topic) &&
          _topicsOf(other).any((value) => value.key == topic)) {
        due.add(deadline);
      }
    }
    for (final item in _draft) {
      if (contacts[(item.subject, _key(item.topic))] == null) {
        due.add(dueFrom(date));
      }
    }
    due.sort();
    var slots = 0;
    var day = date;
    var possible = false;
    for (final (index, deadline) in due.indexed) {
      while (day.isBefore(deadline)) {
        day = day.add(const Duration(days: 1));
        final found = _slotsOn(day);
        slots += found;
        possible = possible || found > 0;
      }
      // Sem dia de estudo antes da prova não há o que cobrar.
      if (possible && index >= slots) return false;
    }
    return true;
  }

  /// Vagas que um dia futuro deve ter para retomadas.
  int _slotsOn(DateTime date) {
    final available = availableOn(date);
    if (available <= 0 || (_daysToExam(date) ?? 99) <= 0) return 0;
    if (date == mockDate) return 0;
    if (studyBudget(available) < _shortDayLimit) return 1;
    var slots = dayRules(available).activities - 1;
    if (date == essayDate) slots--;
    // A primeira sessão depois do simulado é quase toda da correção.
    if (mockDate != null && date.difference(mockDate!).inDays == 2) slots--;
    return max(0, slots);
  }

  /// Matéria que decide a nota: parte grande e acima da média das demais. Com
  /// pesos iguais nenhuma se destaca.
  bool _core(String subject) =>
      weight[subject]! > 1 / goal.levels.length + 1e-9 &&
      (inventory[subject]?.examShare ?? weight[subject]!) >= coreShare;

  /// Matéria que decide a nota, já na reta final dela.
  bool _inFinal(String subject) {
    final from = _finalStart;
    return from != null && _core(subject) && !_today.isBefore(from);
  }

  int _minutesToday(_DayPlan plan, String subject) =>
      plan.blocks
          .where((b) => b.subjectKey == subject && !_isWholeExam(b))
          .fold<int>(0, (sum, b) => sum + b.minutes) +
      _draft
          .where((item) => item.subject == subject)
          .fold<int>(0, (sum, item) => sum + item.preferred);

  /// Se a matéria ainda pode receber estudo novo hoje.
  bool _open(
    _DayPlan plan,
    String subject,
    int subjects,
    int? daysToExam,
    int extra,
  ) {
    final today =
        plan.blocks
            .where(
              (b) =>
                  b.subjectKey == subject &&
                  !_isWholeExam(b) &&
                  !_isRecall(b.activity),
            )
            .length +
        _draft.where((i) => i.subject == subject && !i.recall).length;
    final heavy = target[subject]! >= 0.3;
    final times = max(
      heavy ? 2 : 1,
      (dayRules(plan.available).activities / subjects).ceil(),
    );
    if (today >= times + extra) return false;
    if (maxSubjectPerDay - _minutesToday(plan, subject) < minPracticeBlock) {
      return false;
    }
    // Na reta final não vale abrir matéria fraca que quase não pontua.
    return !skipped(
      info[subject]!,
      subjects,
      emergency: emergency,
      closing: daysToExam != null && daysToExam <= finalStretchDays,
    );
  }

  int _idle(DateTime date, String subject) => date
      .difference(
        lastSeen[subject] ?? firstDay.subtract(const Duration(days: 1)),
      )
      .inDays;

  /// Piso de contato: a matéria parada há mais tempo que o limite.
  String? _overdue(_DayPlan plan, List<String> pool, int? daysToExam) {
    final usual = maxIdleDays(daysToExam);
    String? found;
    for (final subject in pool) {
      final idle = _idle(plan.date, subject);
      // Quem não enche um bloco por semana pode esperar uma semana.
      final small = target[subject]! * typicalWeek < maxPracticeBlock;
      if (idle < max(small ? 7 : 5, usual) ||
          _minutesToday(plan, subject) > 0) {
        continue;
      }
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
      plan.blocks.any((b) => b.subjectKey == subject && _key(b.topic) == key) ||
      _draft.any((i) => i.subject == subject && _key(i.topic) == key);

  /// Próximo estudo da matéria: tópico novo, etapa que falta de um já visto ou
  /// o visto há mais tempo. Enquanto há tópico inédito, não se repete: as
  /// voltas ficam com as retomadas.
  _Pick? _pick(
    _DayPlan plan,
    String subject,
    int? daysToExam,
    ActivityMix mix, {
    bool long = false,
    bool repeat = false,
  }) {
    final all = _topicsOf(subject);
    final lastDays = daysToExam != null && daysToExam <= 2;
    final hard =
        goal.levels[subject] == SubjectLevel.never ||
        goal.levels[subject] == SubjectLevel.hard;
    final closing = _inFinal(subject);
    final source = inventory[subject];
    _Pick? pick(_Topic topic, StudyActivity activity) {
      final name = activity == StudyActivity.theory
          ? topic.reading
          : topic.practice;
      final id = source?.contentKeys[(activity, name)];
      final content = (subject, activity, name, id);
      if (plan.content.contains(content) ||
          _draft.any((item) => item.content == content)) {
        return null;
      }
      final read =
          contacts[(subject, topic.key)]?.done.contains(StudyActivity.theory) ??
          false;
      return (
        activity: activity,
        topic: name,
        fresh: activity == StudyActivity.theory && !read,
        reason: closing && !lastDays
            ? coreFinalReason(
                examShare: source?.examShare,
                estimated: source?.shareEstimated ?? false,
              )
            : null,
      );
    }

    final started = _started(subject);
    // Quem já passou da fatia não abre tópico, salvo a matéria que decide a
    // nota quando a reta final está chegando.
    final canOpen =
        (!started || !_ahead(plan, subject) || _behind(subject)) &&
        _canOpen(plan, subject);
    // Falta teoria na mistura: o tópico novo começa por ela.
    final studyMinutes = theoryMinutes + questionMinutes;
    final needsTheory =
        !closing &&
        (daysToExam == null || daysToExam > 14) &&
        theoryMinutes * (mix.theory + mix.questions) <
            studyMinutes * mix.theory;
    _Pick? pending, untouched, practice;
    DateTime? oldest;
    for (final topic in all) {
      final contact = contacts[(subject, topic.key)];
      final used = _usedToday(plan, subject, topic.key);
      final steps = _steps(subject, topic, daysToExam);
      if (contact == null) {
        // Sem teoria na véspera, matéria difícil não abre tópico novo.
        // Perto da prova, tópico novo só para quem ainda não viu nada.
        if (steps.isEmpty || lastDays && (hard || started)) continue;
        if (!used && canOpen) {
          // Quem não começa pela teoria abre primeiro o que tem questões.
          final first =
              !closing &&
                  (long || needsTheory) &&
                  steps.contains(StudyActivity.theory)
              ? StudyActivity.theory
              : steps.first;
          // Em dia longo vale a ordem do acervo, que rende blocos maiores.
          if (!hard &&
              dayRules(plan.available).activities <= 3 &&
              first == StudyActivity.questions) {
            practice ??= pick(topic, first);
          } else {
            untouched ??= pick(topic, first);
          }
        }
        continue;
      }
      if (used) continue;
      final age = contact.first == null
          ? 0
          : plan.date.difference(contact.first!).inDays;
      // Antes da primeira retomada o tópico espera na fila dela.
      if (!contact.retaken && age < spacedRetakeStart) continue;
      final step = steps.where((s) => !contact.done.contains(s)).firstOrNull;
      if (step == null || closing && step == StudyActivity.theory) continue;
      if (oldest == null || contact.last.isBefore(oldest)) {
        final found = pick(topic, step);
        if (found != null) (pending, oldest) = (found, contact.last);
      }
    }
    untouched = practice ?? untouched;
    if (untouched != null) return untouched;
    if (_hasUnseen(subject) && !lastDays && !repeat) return null;
    if (pending != null) return pending;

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
    final preferred = !closing && mix.theory > 0 && (long || needsTheory)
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
  DateTime? get _finalStart {
    if (goal.examDate == null) return null;
    final exam = _civil(goal.examDate!);
    return exam.subtract(
      Duration(days: finalStretchFor(exam.difference(firstDay).inDays)),
    );
  }

  bool _heavy(String subject) =>
      weight[subject]! >= 1 / goal.levels.length - 1e-9;

  /// Blocos de estudo que a matéria ainda deve receber entre duas datas.
  double _blocksBetween(String subject, DateTime from, DateTime to) =>
      target[subject]! *
      typicalWeek *
      max(0, to.difference(from).inDays) /
      7 /
      maxPracticeBlock;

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

  /// Avisa o plano de emergência e o conteúdo que não cabe até a prova.
  void reportLimits(_DayPlan first) {
    final exam = goal.examDate;
    if (exam == null || !first.date.isBefore(_civil(exam))) return;
    if (emergency) first.issue(CalendarIssueKind.emergency);
    var available = 0;
    for (
      var date = start;
      date.isBefore(_civil(exam));
      date = date.add(const Duration(days: 1))
    ) {
      available += studyBudget(availableOn(date));
    }
    var unseen = 0;
    for (final subject in goal.levels.keys) {
      unseen += _topicsOf(subject)
          .where((t) => t.key.isNotEmpty && contacts[(subject, t.key)] == null)
          .length;
    }
    final needed = unseen * minutesPerTopic;
    if (needed > available) {
      first.issue(
        CalendarIssueKind.contentDeficit,
        minutes: needed,
        available: available,
      );
    }
  }

  /// Faixa de duração pelo tipo de atividade e o motivo do bloco.
  _Item? _mainItem(
    _DayPlan plan,
    String subject,
    _Pick pick, {
    required int room,
    required int? daysToExam,
    required bool short,
    required int? idle,
  }) {
    final level = goal.levels[subject]!;
    final hard = level == SubjectLevel.never || level == SubjectLevel.hard;
    final theory = pick.activity == StudyActivity.theory;
    final far = daysToExam == null || daysToExam > 14;
    final deep = theory && !short && far && (pick.fresh || hard);
    final available = _floor5(
      min(room, maxSubjectPerDay - _minutesToday(plan, subject)),
    );
    if (available < minPracticeBlock) return null;
    final long = deep && available >= minDeepBlock;
    final low = long ? minDeepBlock : minPracticeBlock;
    // O bloco curto de teoria pode esticar quando sobra tempo num dia normal.
    final high = theory && (!short || !_isShort(studyBudget(plan.available)))
        ? maxDeepBlock
        : maxPracticeFor(plan.available);
    final source = inventory[subject];
    final lastDays = daysToExam != null && daysToExam <= 2;
    // Quem decide a nota tem muitos tópicos a abrir: teoria em bloco menor.
    // Em dia longo sobra tempo, e o bloco inteiro volta.
    final brief = theory && _core(subject) && plan.available <= 240;
    return _Item(
      (
        subject,
        pick.activity,
        pick.topic,
        source?.contentKeys[(pick.activity, pick.topic)],
      ),
      pick.reason ??
          (theory && hard && !lastDays
              ? theoryReason(
                  examShare: source?.examShare,
                  estimated: source?.shareEstimated ?? false,
                )
              : subjectReason(
                  level: level,
                  mastery: mastery[subject]!,
                  attempted: source?.attempted ?? 0,
                  correct: source?.correct ?? 0,
                  examShare: source?.examShare,
                  estimated: source?.shareEstimated ?? false,
                  eliminatory: source?.minimumCorrect != null,
                  idleDays: idle,
                  daysToExam: daysToExam,
                )),
      low: brief ? minPracticeBlock : low,
      preferred: short
          ? min(minPracticeBlock, available)
          : min(long && !brief ? 50 : maxPracticeBlock, available),
      high: min(brief ? min(high, coreTheoryBlock) : high, available),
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
          // Matéria leve com tópico inédito só revisa na retomada programada.
          if (!_core(subject) &&
              _hasUnseen(subject) &&
              !_retakeDue(contact, plan.date)) {
            continue;
          }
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
      for (final item in _draft)
        if (item.recall) item.subject,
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
            .length +
        _draft
            .where((i) => i.subject == subject && i.activity == item.$2)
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
      (subject, activity, topic, _contentId(subject, activity, topic)),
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
