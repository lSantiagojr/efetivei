part of 'study_calendar.dart';

/// Ordem dos blocos no dia: simulado, teoria nova, redação, correções, estudo
/// (o mais difícil primeiro), memória e fechamento.
enum _Rank {
  mock,
  theory,
  rubric,
  essay,
  grading,
  correction,
  retry,
  study,
  wildcard,
  recall,
  rewrite,
  strategy,
  notebook,
}

/// Bloco candidato de um dia, com a faixa de duração e o motivo.
final class _Unit {
  _Unit(
    this.rank,
    this.content, {
    required this.low,
    required this.high,
    required this.reason,
    int? preferred,
    this.difficulty = 0,
    this.priority = 0,
  }) : preferred = preferred ?? high,
       minutes = low;

  /// Bloco de duração fixa.
  _Unit.fixed(this.rank, this.content, int length, String text)
    : low = length,
      preferred = length,
      high = length,
      reason = ((_) => text),
      difficulty = 0,
      priority = 0,
      minutes = length;

  final _Rank rank;
  final _Content content;
  final int low, preferred, high;
  final double difficulty, priority;
  final String Function(int minutes) reason;
  int minutes;

  String get subject => content.$1;
  StudyActivity get activity => content.$2;
  bool get whole => subject == wholeExamKey;
}

/// Contatos com um tópico; [contacts] conta dias diferentes. [first] nulo vem
/// de respostas fora do cronograma.
final class _Memory {
  _Memory([this.contacts = 0]);
  DateTime? first, last;
  int contacts;

  /// Refações no caderno de erros.
  DateTime? lastRedo;
  int redone = 0;
}

final class _Mock {
  _Mock(this.date, this.topic, this.minutes);
  final DateTime date;
  final String? topic;
  final int minutes;
  int corrected = 0;
  bool retried = false;

  bool get full =>
      topic != diagnosticTopic &&
      topic != miniMockTopic &&
      topic != partialTopic;
  bool get retakable => full || topic == partialTopic;
  int get correction => (minutes * mockCorrectionShare / 5).ceil() * 5;
}

final class _Essay {
  _Essay(this.date, this.theme);
  final DateTime date;
  final String? theme;
  bool graded = false, rewritten = false;
}

/// Nome do tópico na leitura e no banco: pode diferir, a chave não.
typedef _Names = ({String? reading, String? practice});

/// Simulado marcado para uma data; [essay] é a redação que abre o parcial.
typedef _Sitting = ({int minutes, String? topic, String reason, int essay});

const _sevenDays = Duration(days: 7);

/// Quanto para trás o tempo de cada matéria conta para escolher a próxima.
const _balanceWindow = Duration(days: 21);

const _authors = {
  'piaget',
  'vygotsky',
  'wallon',
  'freire',
  'libaneo',
  'ferreiro',
  'pain',
  'fernandez',
  'autores',
};

String _key(String? topic) => topic == null ? '' : fold(topic);
int _floor5(int minutes) => minutes <= 0 ? 0 : minutes ~/ 5 * 5;
int _ceil5(int minutes) => minutes <= 0 ? 0 : (minutes + 4) ~/ 5 * 5;
bool _isRecall(StudyActivity activity) =>
    activity == StudyActivity.review || activity == StudyActivity.flashcards;

/// Monta uma janela de dias: eventos da prova toda, redação e, no tempo que
/// sobra, o estudo por fatia, cobertura e retomada.
final class _Planner {
  _Planner(
    this.goal,
    this.strategy,
    this.inventory,
    this.reviewOnly,
    this.dates,
    this.availableOn,
    this.agenda,
    List<StudyCalendarBlock> past, {
    Map<String, double> boost = const {},
  }) : start = dates.isEmpty ? DateTime.utc(1) : dates.first {
    // A ordem dentro do dia importa (a correção vem depois da redação) e
    // [List.sort] não a preserva.
    final history = [
      for (final (_, block)
          in past.indexed.toList()..sort((a, b) {
            var order = a.$2.date.compareTo(b.$2.date);
            if (order == 0) {
              order = a.$2.startMinute.compareTo(b.$2.startMinute);
            }
            return order == 0 ? a.$1.compareTo(b.$1) : order;
          }))
        block,
    ];
    firstDay = history.isEmpty ? start : history.first.date;
    exam = goal.examDate == null ? null : _civil(goal.examDate!);
    preparation = exam?.difference(firstDay).inDays;
    regime = regimeFor(preparation);
    info = subjectInfo(goal, inventory, boost: boost);
    target = {
      for (final MapEntry(:key, :value) in info.entries) key: value.target,
    };
    priority = priorityTopics(info);
    for (final key in goal.levels.keys) {
      for (final topic in inventory[key]?.studiedTopics ?? const <String>[]) {
        memory[(key, _key(topic))] = _Memory(1);
      }
    }
    final recent = start.subtract(_balanceWindow);
    for (final block in history) {
      record(block, counted: !block.date.isBefore(recent));
    }
    _steady(history);
  }

  final Goal goal;
  final StudyStrategy strategy;
  final Map<String, StudyInventory> inventory;
  final bool reviewOnly;
  final List<DateTime> dates;
  final DateTime start;

  /// Minutos que o aluno tem numa data, já descontando pausas e a prova.
  final int Function(DateTime) availableOn;

  /// Se há matérias agendadas na data (sempre, no ciclo).
  final bool Function(DateTime) agenda;

  late final DateTime firstDay;
  late final DateTime? exam;
  late final int? preparation;
  late final StudyRegime regime;
  late final Map<String, SubjectInfo> info;
  late Map<String, double> target;
  late final Set<(String, String)> priority;

  final memory = <(String, String), _Memory>{};
  final spent = <String, int>{};
  final lastSeen = <String, DateTime>{};
  final mocks = <_Mock>[];
  final essays = <_Essay>[];
  final partContacts = <(String, int), int>{};
  final partLast = <String, DateTime>{};

  /// Primeiro dia estudado de que se tem registro.
  DateTime? studyStart;
  final wildcards = <int>{};
  bool rubricSeen = false, strategySeen = false, practiced = false;
  bool optionalSeen = false;

  // Marcados para a janela.
  final sittings = <DateTime, _Sitting>{};
  final essayDays = <DateTime, int>{};
  DateTime? rubricDay, strategyDay;
  final wildcardDays = <DateTime>{};

  /// Simulado ou redação que não coube em dia nenhum.
  final problems = <(CalendarIssueKind, StudyActivity, int?)>[];

  bool get emergency => regime == StudyRegime.emergency;
  int? left(DateTime date) => exam?.difference(date).inDays;
  int weekOf(DateTime date) => (date.difference(firstDay).inDays / 7).floor();
  int capacity(DateTime date) => availableOn(date) <= 0 || !agenda(date)
      ? 0
      : dayCapacity(date, availableOn(date), left(date));

  int get noNew => preparation == null ? 0 : noNewDays(preparation!);
  bool _noNewContent(DateTime date) {
    final days = left(date);
    return days != null && days <= noNew;
  }

  // ---------------------------------------------------------------- memória

  /// Registra um bloco que o próprio gerador acabou de pôr. Simulados,
  /// redações e correções já foram anotados na escolha.
  void recordStudy(StudyCalendarBlock block) {
    if (block.subjectKey != wholeExamKey) return record(block);
    switch (block.activity) {
      case StudyActivity.rubric:
        rubricSeen = true;
      case StudyActivity.strategy:
        if (block.topic != logisticsTopic) strategySeen = true;
      default:
        if (block.reason?.startsWith('Reforço') ?? false) {
          wildcards.add(weekOf(block.date));
        }
    }
  }

  void record(StudyCalendarBlock block, {bool counted = true}) {
    if (block.reason?.startsWith(optionalPrefix) ?? false) {
      optionalSeen = true;
      return;
    }
    final date = block.date;
    final subject = block.subjectKey;
    if (block.reason?.startsWith('Reforço') ?? false) {
      wildcards.add(weekOf(date));
    }
    switch (block.activity) {
      case StudyActivity.mockExam:
        mocks.add(_Mock(date, block.topic, block.minutes));
        return;
      case StudyActivity.essay:
        essays.add(_Essay(date, block.topic));
        return;
      case StudyActivity.grading:
        // Com duas redações abertas, a etapa é da mais antiga com esse tema.
        (essays.where((e) => !e.graded && e.theme == block.topic).firstOrNull ??
                    essays.lastOrNull)
                ?.graded =
            true;
        return;
      case StudyActivity.rewrite:
        (essays
                        .where((e) => !e.rewritten && e.theme == block.topic)
                        .firstOrNull ??
                    essays.lastOrNull)
                ?.rewritten =
            true;
        return;
      case StudyActivity.rubric:
        rubricSeen = true;
        return;
      case StudyActivity.strategy:
        if (block.topic != logisticsTopic) strategySeen = true;
        return;
      default:
    }
    if (subject == wholeExamKey) {
      if (block.topic == mockRetryTopic) {
        mocks.where((m) => m.retakable).lastOrNull?.retried = true;
      } else if (block.topic == null) {
        var minutes = block.minutes;
        for (final mock in mocks) {
          final need = mock.correction - mock.corrected;
          if (need <= 0) continue;
          final used = min(need, minutes);
          mock.corrected += used;
          minutes -= used;
          if (minutes == 0) break;
        }
      }
      return;
    }
    final state = memory[(subject, _key(block.topic))] ??= _Memory();
    if (state.last != date) state.contacts++;
    if (block.reason == topicNotebookReason) {
      state.redone++;
      state.lastRedo = date;
    }
    state.first ??= date;
    state.last = date;
    lastSeen[subject] = date;
    if (studyStart == null || date.isBefore(studyStart!)) studyStart = date;
    final practice = block.activity == StudyActivity.questions;
    practiced = practiced || practice;
    if (info[subject]?.part case final part? when practice) {
      partContacts.update(
        (part, weekOf(date)),
        (n) => n + 1,
        ifAbsent: () => 1,
      );
      partLast[part] = block.date;
    }
    if (counted) {
      spent.update(
        subject,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
    }
  }

  /// Com desempenho registrado, a divisão muda aos poucos em relação ao que a
  /// semana anterior realmente teve.
  void _steady(List<StudyCalendarBlock> past) {
    if (!inventory.values.any((source) => source.attempted > 0)) return;
    final from = start.subtract(_sevenDays);
    final week = <String, int>{};
    final studied = <DateTime>{};
    for (final block in past) {
      if (block.date.isBefore(from)) continue;
      if (block.reason?.startsWith(optionalPrefix) ?? false) continue;
      if (!goal.levels.containsKey(block.subjectKey)) continue;
      studied.add(block.date);
      week.update(
        block.subjectKey,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );
    }
    final total = week.values.fold(0, (a, b) => a + b);
    if (studied.length < 3) return;
    target = limitShift(target, {
      for (final entry in week.entries) entry.key: entry.value / total,
    });
    // O atraso acumulado faria a semana saltar mais do que o limite, então ele
    // é perdoado.
    for (final key in goal.levels.keys) {
      spent[key] = max(week[key] ?? 0, (target[key]! * total).round());
    }
  }

  // ------------------------------------------------- eventos da prova toda

  List<String> themes() => {
    for (final key in goal.levels.keys)
      ...?inventory[key]?.topics[StudyActivity.essay]?.whereType<String>(),
  }.toList();

  int? get _fullDuration {
    final exams = {
      for (final key in goal.levels.keys) ...?inventory[key]?.mockExams,
    };
    if (exams.isEmpty) return null;
    return exams.values.first ?? goal.durationMinutes ?? 0;
  }

  String? get _mockId =>
      {for (final key in goal.levels.keys) ...?inventory[key]?.mockExams}
          .keys
          .firstOrNull;

  /// Marca simulados, redações, estratégia e reforço das datas da janela.
  void planEvents() {
    if (reviewOnly || dates.isEmpty) return;
    _planMocks();
    _planEssays();
    _planStrategy();
    _planWildcards();
  }

  void _planMocks() {
    final full = _fullDuration;
    if (full == null) {
      problems.add((
        CalendarIssueKind.missingContent,
        StudyActivity.mockExam,
        null,
      ));
      return;
    }
    if (full <= 0) {
      problems.add((
        CalendarIssueKind.missingDuration,
        StudyActivity.mockExam,
        null,
      ));
      return;
    }
    _planDiagnostic(full);
    if (emergency) {
      _planPartial(full);
    } else {
      _planFullMocks(full);
      _planMiniMocks();
    }
  }

  void _planDiagnostic(int full) {
    if (mocks.isNotEmpty || full <= maxDiagnosticBlock) return;
    for (final date in dates) {
      if (date.difference(firstDay).inDays > 2) return;
      final room = capacity(date);
      if (room < minDiagnosticBlock || (left(date) ?? 99) <= 3) continue;
      var length = min(maxDiagnosticBlock, full ~/ 2);
      if (emergency) {
        var total = 0;
        for (
          var day = firstDay;
          day.isBefore(exam!);
          day = day.add(const Duration(days: 1))
        ) {
          total += capacity(day);
        }
        length = min(
          45,
          (total * emergencyDiagnosticShare / (1 + mockCorrectionShare))
              .floor(),
        );
      }
      // Cabe no mesmo dia com a correção.
      length = _floor5(min(length, (room / (1 + mockCorrectionShare)).floor()));
      if (length < minDiagnosticBlock) continue;
      sittings[date] = (
        minutes: length,
        topic: diagnosticTopic,
        reason: diagnosticReason,
        essay: 0,
      );
      return;
    }
  }

  /// Um parcial de metade da prova no 4º ou 5º dia de estudo.
  void _planPartial(int full) {
    final found = _partial(full);
    if (found == null || !dates.contains(found.date)) return;
    final (:date, :length, :essay) = found;
    sittings[date] = (
      minutes: length - essay,
      topic: partialTopic,
      reason: essay > 0 ? partialWithEssayReason : partialReason,
      essay: essay,
    );
  }

  /// Data, duração e minutos de redação do parcial que ainda vai acontecer.
  ({DateTime date, int length, int essay})? _partial(int full) {
    if (preparation! < 4 || mocks.any((m) => m.topic == partialTopic)) {
      return null;
    }
    final study = <DateTime>[
      for (var i = 0; i < preparation!; i++)
        if (capacity(firstDay.add(Duration(days: i))) > 0)
          firstDay.add(Duration(days: i)),
    ];
    final half = _ceil5((full + 1) ~/ 2);
    final options = [
      for (final date in study.skip(partialDayIndex))
        if (left(date)! > 2) date,
    ];
    if (options.isEmpty) return null;
    final date =
        options.take(2).where((d) => capacity(d) >= half).firstOrNull ??
        options.take(2).reduce((a, b) => capacity(b) > capacity(a) ? b : a);
    final length = min(half, capacity(date));
    if (length < minDiagnosticBlock) return null;
    final essay =
        goal.essay == true &&
            themes().isNotEmpty &&
            length >= minEssayBlock + minDiagnosticBlock
        ? minEssayBlock
        : 0;
    return (date: date, length: length, essay: essay);
  }

  /// Duração do simulado completo numa data; zero se o dia não comporta.
  int _fullLength(DateTime date, int full) {
    var length = full;
    final days = left(date);
    if (days != null && days <= 2) return 0;
    // Dia que não comporta a prova inteira faz a objetiva, se couber.
    if (length > capacity(date)) length = min(full, objectiveMockMinutes);
    return length <= capacity(date) ? length : 0;
  }

  /// O melhor dia entre [from] e [to]: o que comporta a prova mais longa e,
  /// no empate, o de mais tempo e mais tarde.
  DateTime? _bestDay(DateTime from, DateTime to, int full) {
    DateTime? best;
    var score = 0;
    for (
      var date = from;
      !date.isAfter(to);
      date = date.add(const Duration(days: 1))
    ) {
      // Depois do diagnóstico vale o mesmo intervalo dos simulados.
      final since = date.difference(firstDay).inDays;
      if (preparation! >= 28 && since < mockSpacingMin) continue;
      if (since < 4) continue;
      final length = _fullLength(date, full);
      if (length == 0) continue;
      final value = length * 10000 + capacity(date);
      if (value >= score) (best, score) = (date, value);
    }
    return best;
  }

  List<DateTime> _fullMockDates(int full) {
    final found = <DateTime>[];
    DateTime back(DateTime date, int days) =>
        date.subtract(Duration(days: days));
    var next =
        _bestDay(back(exam!, lastMockMax), back(exam!, lastMockMin), full) ??
        _bestDay(back(exam!, 14), back(exam!, 3), full);
    while (next != null) {
      found.add(next);
      if (preparation! < 28) break;
      next =
          _bestDay(
            back(next, mockSpacingMax),
            back(next, mockSpacingMin),
            full,
          ) ??
          _bestDay(back(next, 21), back(next, mockSpacingMin), full);
    }
    return found;
  }

  void _planFullMocks(int full) {
    final last = mocks.where((m) => m.full).lastOrNull?.date;
    void book(DateTime date) {
      if (!dates.contains(date) || sittings.containsKey(date)) return;
      final length = _fullLength(date, full);
      sittings[date] = (
        minutes: length,
        topic: length < full ? objectiveTopic : null,
        reason: length >= full ? mockExamReason : shortMockReason,
        essay: 0,
      );
    }

    if (exam == null) {
      DateTime? best;
      for (final date in dates) {
        if (sittings.containsKey(date) || _fullLength(date, full) == 0) {
          continue;
        }
        if (last != null && date.difference(last).inDays < longMockSpacing) {
          continue;
        }
        if (best == null || capacity(date) >= capacity(best)) best = date;
      }
      if (best != null) book(best);
    } else {
      if (preparation! < fullMockPreparation) return;
      _fullMockDates(full).forEach(book);
    }
    final possible = dates.any((date) => _fullLength(date, full) > 0);
    final due = exam == null
        ? last == null || dates.last.difference(last).inDays >= longMockSpacing
        : preparation! >= 28 && _fullMockDates(full).isEmpty;
    if (!possible && due && dates.any((date) => capacity(date) > 0)) {
      problems.add((
        CalendarIssueKind.insufficientTime,
        StudyActivity.mockExam,
        full,
      ));
    }
  }

  /// Um por semana sem simulado maior, fora dos últimos dias.
  void _planMiniMocks() {
    if (preparation != null && preparation! < fullMockPreparation) return;
    if (inventory.values.every(
      (s) => s.topics[StudyActivity.questions]?.isEmpty ?? true,
    )) {
      return;
    }
    const needed = miniMockMinutes + minCorrectionBlock;
    final full = _fullDuration!;
    final planned = exam == null || preparation! < fullMockPreparation
        ? const <DateTime>[]
        : _fullMockDates(full);
    for (final week in {for (final date in dates) weekOf(date)}) {
      final from = firstDay.add(Duration(days: 7 * week));
      final days = [for (var i = 0; i < 7; i++) from.add(Duration(days: i))];
      if (mocks.any((m) => weekOf(m.date) == week) ||
          days.any((d) => planned.contains(d) || sittings.containsKey(d))) {
        continue;
      }
      DateTime? best;
      for (final date in _restOfWeek(week)) {
        if (capacity(date) < needed ||
            (left(date) ?? 99) <= 2 ||
            _afterSitting(date)) {
          continue;
        }
        if (best == null || capacity(date) >= capacity(best)) best = date;
      }
      if (best != null && dates.contains(best)) {
        sittings[best] = (
          minutes: miniMockMinutes,
          topic: miniMockTopic,
          reason: _miniReason(),
          essay: 0,
        );
      }
    }
  }

  String _miniReason() {
    final parts = <String, double>{};
    for (final value in info.values) {
      if (value.examPart case final part?) {
        parts[part.name] = (parts[part.name] ?? 0) + value.weight;
      }
    }
    final heavy = parts.isEmpty
        ? null
        : parts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    return 'Mini-simulado: 20 questões cronometradas'
        '${heavy == null ? ' do que mais pesa' : ' de $heavy'}';
  }

  /// Redações por semana: uma, ou a cada duas quando vale pouco.
  int get _essaySpacing {
    final share = inventory.values
        .map((source) => source.essayShare)
        .nonNulls
        .firstOrNull;
    return share == null || share >= essayRelevantShare ? 1 : 2;
  }

  /// Dias da semana que ainda não passaram: num plano refeito no meio dela, o
  /// melhor dia pode já ter ficado para trás.
  List<DateTime> _restOfWeek(int week) => [
    for (var i = 0; i < 7; i++)
      if (firstDay.add(Duration(days: 7 * week + i)) case final date
          when !date.isBefore(dates.first))
        date,
  ];

  /// Minutos livres para a redação. O mini-simulado, com a correção, divide o
  /// dia com ela: pode ser o único dia longo da semana.
  int _essayRoom(DateTime date) {
    final sitting = sittings[date];
    if (sitting == null) return capacity(date);
    if (sitting.topic != miniMockTopic) return 0;
    return capacity(date) -
        _ceil5((sitting.minutes * (1 + mockCorrectionShare)).ceil());
  }

  bool _essayFits(DateTime date, int minimum) =>
      (left(date) ?? 99) > 2 &&
      _essayRoom(date) >= minimum &&
      // O dia depois de um simulado é da correção.
      !_afterSitting(date);

  bool _afterSitting(DateTime date) {
    // O diagnóstico da emergência já é corrigido no próprio dia.
    bool frees(String? topic) =>
        topic == miniMockTopic || emergency && topic == diagnosticTopic;
    var day = date.subtract(const Duration(days: 1));
    for (var i = 0; i < 3; i++) {
      final sitting = sittings[day];
      if (sitting != null) return !frees(sitting.topic);
      if (mocks.any((m) => m.date == day && !frees(m.topic))) {
        return true;
      }
      if (capacity(day) > 0) return false;
      day = day.subtract(const Duration(days: 1));
    }
    return false;
  }

  void _planEssays() {
    if (goal.essay != true) return;
    if (themes().isEmpty) {
      problems.add((
        CalendarIssueKind.missingContent,
        StudyActivity.essay,
        null,
      ));
      return;
    }
    void choose(Iterable<DateTime> options, {DateTime? from}) {
      for (final minimum in [minEssayBlock, smallEssayBlock]) {
        final fits = options.where((d) => _essayFits(d, minimum)).toList();
        if (fits.isEmpty) continue;
        // Perto do meio da semana e, se der, com a correção no mesmo dia.
        int cost(DateTime d) =>
            (_essayRoom(d) >= minimum + minGradingBlock ? 0 : 100) +
            (sittings.containsKey(d) ? 200 : 0) +
            (from == null ? 0 : (d.difference(from).inDays - 2).abs());
        final date = fits.reduce((a, b) => cost(b) < cost(a) ? b : a);
        if (dates.contains(date)) {
          essayDays[date] = min(maxEssayBlock, _floor5(_essayRoom(date)));
        }
        return;
      }
      if (options.any((d) => dates.contains(d) && capacity(d) > 0)) {
        problems.add((
          CalendarIssueKind.insufficientTime,
          StudyActivity.essay,
          minEssayBlock,
        ));
      }
    }

    if (emergency) {
      final study = [
        for (var i = 0; i < preparation!; i++)
          if (capacity(firstDay.add(Duration(days: i))) > 0)
            firstDay.add(Duration(days: i)),
      ];
      final useful = study.fold(0, (sum, d) => sum + capacity(d));
      final wanted = preparation! <= 3 || useful < twoEssayBudget
          ? 1
          : preparation! <= shortEssayDays
          ? shortEssayCount
          : 2;
      var have =
          essays.length + sittings.values.where((s) => s.essay > 0).length;
      // Um parcial depois desta janela também traz uma redação, se houver
      // simulado no acervo e tempo para os dois.
      final full = _fullDuration ?? 0;
      final partial = full > 0 ? _partial(full) : null;
      if (partial != null &&
          partial.essay > 0 &&
          partial.date.isAfter(dates.last)) {
        have++;
      }
      // Primeiro do segundo dia de estudo em diante.
      for (final date in [...study.skip(1), ...study.take(1)]) {
        if (have >= wanted) break;
        if (!_essayFits(date, smallEssayBlock)) continue;
        if (essays.any((e) => e.date == date)) continue;
        if (dates.contains(date)) {
          essayDays[date] = min(minEssayBlock, _floor5(_essayRoom(date)));
        }
        have++;
      }
    } else {
      for (final week in {for (final date in dates) weekOf(date)}) {
        if (week % _essaySpacing != 0) continue;
        if (essays.any((e) => weekOf(e.date) == week)) continue;
        final from = firstDay.add(Duration(days: 7 * week));
        choose(_restOfWeek(week), from: from);
      }
    }
    final first = [
      ...essayDays.keys,
      for (final MapEntry(:key, :value) in sittings.entries)
        if (value.essay > 0) key,
    ]..sort();
    if (rubricSeen || essays.isNotEmpty || first.isEmpty) return;
    final day = first.first;
    final sameDay = sittings.containsKey(day)
        ? 0
        : essayDays[day]! + rubricBlock + minGradingBlock;
    // Na emergência a grade fica na véspera da 1ª redação, para sobrar estudo.
    if (!emergency && sameDay > 0 && capacity(day) >= sameDay) {
      rubricDay = day;
      return;
    }
    final before = [
      for (final date in dates)
        if (date.isBefore(day) &&
            capacity(date) >= rubricBlock &&
            !sittings.containsKey(date))
          date,
    ];
    rubricDay = before.lastOrNull ?? day;
  }

  void _planStrategy() {
    if (exam == null || strategySeen) return;
    DateTime? best;
    for (final date in dates) {
      final days = left(date)!;
      if (days < 2 ||
          days > 7 ||
          capacity(date) < minReviewBlock ||
          sittings.containsKey(date)) {
        continue;
      }
      if (best == null || (days - 5).abs() < (left(best)! - 5).abs()) {
        best = date;
      }
    }
    // Na emergência vai junto da 1ª redação, se couber.
    final essayDay = (essayDays.keys.toList()..sort()).firstOrNull;
    if (emergency &&
        essayDay != null &&
        capacity(essayDay) >=
            essayDays[essayDay]! + minGradingBlock + strategyBlock) {
      best = essayDay;
    }
    strategyDay = best;
  }

  /// Um bloco por semana, no último dia útil dela.
  void _planWildcards() {
    if (emergency) return;
    for (final week in {for (final date in dates) weekOf(date)}) {
      if (wildcards.contains(week)) continue;
      final from = firstDay.add(Duration(days: 7 * week));
      DateTime? best;
      for (var i = 1; i < 7; i++) {
        final date = from.add(Duration(days: i));
        if (date.isBefore(dates.first) ||
            capacity(date) < 60 ||
            (left(date) ?? 99) <= lastStretchDays ||
            sittings.containsKey(date) ||
            essayDays.containsKey(date) ||
            _afterSitting(date)) {
          continue;
        }
        best = date;
      }
      if (best != null && dates.contains(best)) wildcardDays.add(best);
    }
  }

  // ------------------------------------------------------------------ temas

  /// Inédito enquanto houver, alternando área e atualidades; depois, o usado
  /// há mais tempo.
  String _nextTheme() {
    final all = themes();
    final news = {for (final source in inventory.values) ...source.newsThemes};
    final used = {for (final essay in essays) essay.theme};
    final unused = [
      for (final theme in all)
        if (!used.contains(theme)) theme,
    ];
    if (unused.isEmpty) {
      for (final essay in essays) {
        if (all.contains(essay.theme) &&
            essays.where((e) => e.theme == essay.theme).last == essay) {
          return essay.theme!;
        }
      }
      return all.first;
    }
    final last = essays.lastOrNull?.theme;
    final wantNews = last != null && !news.contains(last);
    return unused.where((t) => news.contains(t) == wantNews).firstOrNull ??
        unused.first;
  }

  // ------------------------------------------------------------------- dia

  void schedule(_DayPlan plan, List<String> order) {
    final date = plan.date;
    for (final subject in order) {
      _reportMissing(plan, subject, max(0, capacity(date) - plan.usedMinutes));
    }
    final room = capacity(date);
    final free = max(0, min(room - plan.usedMinutes, plan.available));
    final rules = dayRules(plan.available);
    final slots = rules.activities - plan.blocks.length;
    final units = <_Unit>[];
    int used() => units.fold(0, (sum, unit) => sum + unit.minutes);
    int rest() => free - used();

    /// Bloco de duração fixa; encolhe até [minimum] se faltar tempo.
    bool add(
      _Rank rank,
      _Content content,
      int length,
      String reason, {
      int? minimum,
    }) {
      final fit = min(length, _floor5(rest()));
      if (fit < (minimum ?? length) || units.length >= slots) return false;
      units.add(_Unit.fixed(rank, content, fit, reason));
      return true;
    }

    _Content whole(StudyActivity activity, String? topic, [String? id]) =>
        (wholeExamKey, activity, topic, id);

    final eve = exam != null && left(date) == 1;
    if (reviewOnly) {
      _reviewOnly(plan, order, units, free, slots);
    } else if (eve) {
      _eve(plan, order, units, free);
    } else if (free > 0) {
      final sitting = sittings[date];
      if (sitting != null) {
        if (sitting.essay > 0) {
          final theme = _nextTheme();
          if (add(
            _Rank.mock,
            whole(StudyActivity.essay, theme),
            sitting.essay,
            'Parcial, 1ª parte: $essayReason',
          )) {
            essays.add(_Essay(date, theme));
          }
        }
        if (add(
          _Rank.mock,
          whole(StudyActivity.mockExam, sitting.topic, _mockId),
          sitting.minutes,
          sitting.reason,
          minimum: minDiagnosticBlock,
        )) {
          mocks.add(_Mock(date, sitting.topic, units.last.minutes));
        } else {
          plan.issue(
            CalendarIssueKind.insufficientTime,
            activity: StudyActivity.mockExam,
            minutes: sitting.minutes,
          );
        }
      }
      _correct(date, units, rest, slots);
      // A redação de ontem sem correção vem antes da próxima.
      for (final essay in essays.where(
        (e) => !e.graded && e.date.isBefore(date),
      )) {
        if (date.difference(essay.date).inDays > 4) continue;
        if (add(
          _Rank.grading,
          whole(StudyActivity.grading, essay.theme),
          emergency ? minGradingBlock : gradingBlock,
          gradingReason,
          minimum: minGradingBlock,
        )) {
          essay.graded = true;
        }
      }
      // A grade não pode tomar o lugar da própria redação.
      final essayNeeds = essayDays.containsKey(date) ? smallEssayBlock : 0;
      if (date == rubricDay && rest() >= rubricBlock + essayNeeds) {
        add(
          _Rank.rubric,
          whole(StudyActivity.rubric, null),
          room >= 150 ? maxRubricBlock : rubricBlock,
          rubricReason,
          minimum: rubricBlock,
        );
      }
      if (essayDays[date] case final length?) {
        final theme = _nextTheme();
        final count = essays.length;
        final share = inventory.values
            .map((s) => s.essayShare)
            .nonNulls
            .firstOrNull;
        final reason =
            '$essayReason'
            '${share == null ? '' : '; vale ${shareText(share)}'}'
            '${count % peerEvery == 0 ? peerHint : ''}';
        if (add(
          _Rank.essay,
          whole(StudyActivity.essay, theme),
          length,
          reason,
          minimum: smallEssayBlock,
        )) {
          essays.add(_Essay(date, theme));
        } else {
          plan.issue(
            CalendarIssueKind.insufficientTime,
            activity: StudyActivity.essay,
            minutes: length,
          );
        }
        final unused = themes().length - essays.length;
        if (left(date) case final days? when unused < days ~/ 7) {
          plan.issue(
            CalendarIssueKind.fewEssayThemes,
            activity: StudyActivity.essay,
          );
        }
      }
      // Correção no mesmo dia da escrita, quando cabe.
      for (final essay in essays.where((e) => !e.graded && e.date == date)) {
        if (add(
          _Rank.grading,
          whole(StudyActivity.grading, essay.theme),
          emergency ? minGradingBlock : gradingBlock,
          gradingReason,
          minimum: minGradingBlock,
        )) {
          essay.graded = true;
        }
      }
      for (final essay in essays) {
        final age = date.difference(essay.date).inDays;
        if (essay.rewritten || !essay.graded || age < 1 || age > 5) continue;
        if (add(
          _Rank.rewrite,
          whole(StudyActivity.rewrite, essay.theme),
          rewriteBlock,
          rewriteReason,
        )) {
          essay.rewritten = true;
          // Uma por dia; a outra entra no esqueleto da véspera.
          break;
        }
      }
      if (date == strategyDay) {
        add(
          _Rank.strategy,
          whole(StudyActivity.strategy, null),
          emergency ? minStrategyBlock : strategyBlock,
          strategyReason,
          minimum: minStrategyBlock,
        );
      }
      _fill(plan, order, units, free, slots);
    }
    _place(plan, units);
    _optional(plan, order);
  }

  /// Correção do que falta de cada simulado e, um a três dias depois, a
  /// refação dos erros.
  void _correct(
    DateTime date,
    List<_Unit> units,
    int Function() rest,
    int slots,
  ) {
    var correctedToday = false;
    var parts = 0;
    for (final mock in mocks) {
      if (date.difference(mock.date).inDays > 7) continue;
      while (mock.corrected < mock.correction && units.length < slots) {
        final need = mock.correction - mock.corrected;
        final length = _floor5(
          min(min(max(need, minCorrectionBlock), maxCorrectionBlock), rest()),
        );
        if (length < minCorrectionBlock) break;
        units.add(
          _Unit.fixed(
            _Rank.correction,
            // Cada parte é um bloco: o mesmo conteúdo não se repete no dia.
            (
              wholeExamKey,
              StudyActivity.review,
              null,
              parts == 0 ? null : 'parte-${parts + 1}',
            ),
            length,
            mockReviewReason,
          ),
        );
        parts++;
        mock.corrected += length;
        correctedToday = true;
      }
    }
    final mock = mocks.where((m) => m.retakable).lastOrNull;
    if (mock == null || mock.retried) return;
    final age = date.difference(mock.date).inDays;
    if (age < 1 ||
        age > 5 ||
        correctedToday && age < 2 ||
        mock.corrected < mock.correction ||
        units.length >= slots ||
        rest() < retryBlock) {
      return;
    }
    units.add(
      _Unit.fixed(
        _Rank.retry,
        (wholeExamKey, StudyActivity.review, mockRetryTopic, null),
        retryBlock,
        mockRetryReason,
      ),
    );
    mock.retried = true;
  }

  /// Simulado, redação e correções já estão em [units]; o resto é estudo,
  /// reforço e caderno de erros.
  void _fill(
    _DayPlan plan,
    List<String> order,
    List<_Unit> units,
    int free,
    int slots,
  ) {
    final date = plan.date;
    final fixed = units.fold(0, (sum, unit) => sum + unit.minutes);
    var remaining = free - fixed;
    if (remaining < minReviewBlock) return;
    final rules = dayRules(plan.available);
    final diagnosticDay = sittings[date]?.topic == diagnosticTopic;

    var notebook = 0;
    // Na emergência o caderno fica com a sobra: o dia é da cobertura.
    if (strategy.spacedReview &&
        practiced &&
        !emergency &&
        !diagnosticDay &&
        remaining >= minPracticeBlock + notebookBlock &&
        // Sobra lugar para o par teoria + questões de quem tem base fraca.
        units.length + 2 < slots) {
      notebook = remaining >= 150 ? maxReviewBlock : notebookBlock;
    }
    _Unit? wildcard;
    if (wildcardDays.contains(date) &&
        remaining - notebook >= wildcardBlock + minPracticeBlock &&
        units.length + 2 < slots) {
      wildcard = _wildcard(plan);
    }

    final study = <_Unit>[];
    final target = remaining - notebook - (wildcard?.minutes ?? 0);
    final room =
        slots -
        units.length -
        (notebook > 0 ? 1 : 0) -
        (wildcard == null ? 0 : 1);
    int sum(int Function(_Unit) of) =>
        study.fold(0, (total, unit) => total + of(unit));
    final excluded = <String>{};
    // Em dia de um bloco só, matéria parada há uma semana vem antes da volta.
    final urgentPart = order.any((subject) {
      final part = info[subject]!.part;
      return part != null &&
          date.difference(partLast[part] ?? firstDay).inDays >=
              idlePartDays - 5;
    });
    var retakesOnly =
        !(urgentPart && target < 2 * minPracticeBlock) &&
        _coverageDue(date, const []) == 0 &&
        !(target < 2 * minPracticeBlock &&
            order.any((subject) => _idle(date, subject)));
    while (study.length < room && sum((u) => u.preferred) < target) {
      final open = target - sum((u) => u.low);
      if (open < minReviewBlock) break;
      // Primeiro as voltas de 1 a 2 dias; depois, a fatia de cada matéria.
      if (retakesOnly) {
        final due = _firstRetake(
          plan,
          order,
          [...units, ...study, ?wildcard],
          rules,
          open,
        );
        if (due != null &&
            _load(plan, [...study, ?wildcard], due.subject) + due.low <=
                maxSubjectPerDay) {
          study.add(due);
          continue;
        }
        retakesOnly = false;
      }
      final subjects = {
        for (final unit in [...units, ...study])
          if (!unit.whole) unit.subject,
      };
      final candidates = [
        for (final subject in order)
          if (!excluded.contains(subject) &&
              !_heavyFull(date, [...study, ?wildcard], subject) &&
              (subjects.length < rules.subjects ||
                  subjects.contains(subject)) &&
              _today(plan, [...study, ?wildcard], subject) + minPracticeBlock <=
                  maxSubjectPerDay)
            subject,
      ];
      if (candidates.isEmpty) break;
      var best = candidates.first;
      var score = _need(plan, study, best);
      for (final subject in candidates.skip(1)) {
        final value = _need(plan, study, subject);
        if (value > score + 1e-9) (best, score) = (subject, value);
      }
      final next = _unitsFor(
        plan,
        [...study, ?wildcard],
        best,
        open,
        room - study.length,
      );
      final added = next.fold(0, (sum, unit) => sum + unit.low);
      if (next.isEmpty ||
          _load(plan, [...study, ?wildcard], best) + added > maxSubjectPerDay) {
        excluded.add(best);
        continue;
      }
      study.addAll(next);
    }

    // Parte dos mínimos e estica até a duração usual e depois até o teto.
    while (study.isNotEmpty && sum((u) => u.low) > target) {
      study.removeLast();
    }
    var spare = target - sum((u) => u.low);
    for (final limit in [(_Unit u) => u.preferred, (_Unit u) => u.high]) {
      var grew = true;
      while (grew && spare >= 5) {
        grew = false;
        for (final unit in study) {
          if (emergency &&
              unit.subject == heaviest &&
              !info[unit.subject]!.underMinimum) {
            continue;
          }
          if (spare >= 5 &&
              unit.minutes + 5 <= limit(unit) &&
              _load(plan, [...study, ?wildcard], unit.subject) + 5 <=
                  maxSubjectPerDay) {
            unit.minutes += 5;
            spare -= 5;
            grew = true;
          }
        }
      }
    }
    units.addAll(study);
    if (wildcard != null) units.add(wildcard);
    // A sobra vai para o caderno de erros.
    if (strategy.spacedReview && (practiced || study.isNotEmpty)) {
      final length = _floor5(min(notebook + spare, maxNotebookBlock));
      if (length >= minReviewBlock && units.length < slots && practiced) {
        // Vincula a refação a um erro observado, sem inventar a matéria do caderno.
        if (length <= maxReviewBlock && !emergency) {
          final candidates =
              [
                for (final subject in order)
                  if (info[subject]!.underMinimum &&
                      _today(plan, units, subject) + length <=
                          maxSubjectPerDay &&
                      (units.any((u) => u.subject == subject) ||
                          units
                                  .where((u) => !u.whole)
                                  .map((u) => u.subject)
                                  .toSet()
                                  .length <
                              rules.subjects))
                    for (final entry
                        in inventory[subject]?.assessment?.topics.entries ??
                            const <MapEntry<String, (int, int)>>[])
                      if (entry.value.$1 > entry.value.$2)
                        (subject, fold(entry.key)),
              ]..sort(
                (a, b) =>
                    _priorityOf(b.$1, b.$2).compareTo(_priorityOf(a.$1, a.$2)),
              );
          for (final (subject, key) in candidates) {
            final last = memory[(subject, key)]?.last;
            if (last == null ||
                date.difference(last).inDays < 2 ||
                !_redoDue(date, memory[(subject, key)]!) ||
                !_hasQuestions(subject, key) ||
                _kindOf(subject, key) == SubjectKind.skill ||
                _usedToday(plan, units, subject, key)) {
              continue;
            }
            units.add(
              _Unit.fixed(
                _Rank.notebook,
                _contentFor(
                  subject,
                  StudyActivity.review,
                  _namesOf(subject)[key]!.practice,
                ),
                length,
                topicNotebookReason,
              ),
            );
            return;
          }
        }
        units.add(
          _Unit.fixed(
            _Rank.notebook,
            (wholeExamKey, StudyActivity.review, notebookTopic, null),
            length,
            notebookReason,
          ),
        );
      }
    }
  }

  /// O mesmo erro volta ao caderno em intervalos crescentes, não dia sim, dia
  /// não: depois da última refação prevista, só as questões novas o cobram.
  bool _redoDue(DateTime date, _Memory state) {
    final last = state.lastRedo;
    if (last == null) return true;
    if (state.redone > notebookRedoGaps.length) return false;
    return date.difference(last).inDays >= notebookRedoGaps[state.redone - 1];
  }

  int _minutesIn(_DayPlan plan, String subject) => plan.blocks
      .where((b) => b.subjectKey == subject)
      .fold(0, (sum, b) => sum + b.minutes);

  /// Minutos já comprometidos da matéria no dia.
  int _load(_DayPlan plan, List<_Unit> study, String subject) =>
      _minutesIn(plan, subject) +
      study
          .where((u) => u.subject == subject)
          .fold(0, (sum, u) => sum + u.minutes);

  int _today(_DayPlan plan, List<_Unit> study, String subject) =>
      _minutesIn(plan, subject) +
      study
          .where((u) => u.subject == subject)
          .fold(0, (sum, u) => sum + u.preferred);

  /// Matéria com conteúdo há tempo demais sem aparecer.
  bool _idle(DateTime date, String subject) {
    final since = lastSeen[subject] ?? studyStart;
    return since != null &&
        _namesOf(subject).isNotEmpty &&
        date.difference(since).inDays >= _idleLimit(subject);
  }

  /// Uma semana. Com mais matérias que dias, a de pouco peso espera até duas,
  /// para a fila não dar a todas o mesmo tempo.
  num _idleLimit(String subject) => info.length <= 7
      ? 7
      : (7 / (target[subject]! * info.length)).clamp(7, 14);

  /// A matéria de maior peso entre as que têm tópicos.
  late final String? heaviest = () {
    String? found;
    for (final subject in info.keys) {
      if (_namesOf(subject).isEmpty) continue;
      if (found == null || info[subject]!.weight > info[found]!.weight) {
        found = subject;
      }
    }
    return found;
  }();

  /// Temas novos da matéria pesada que ainda cabem a [date], na emergência:
  /// o que falta para a cota, dividido pelos dias de estudo que restam.
  int _coverageDue(DateTime date, Iterable<_Unit> study) {
    final subject = heaviest;
    if (!emergency || subject == null || _noNewContent(date)) return 0;
    bool fresh(_Unit u) =>
        u.subject == subject &&
        !memory.containsKey((subject, _key(u.content.$3)));
    final opened = _namesOf(subject).keys
        .where((k) => memory.containsKey((subject, k)))
        .length;
    // Quem tem menos temas que a cota só precisa abrir os que tem.
    final missing =
        min(emergencyHeavyTopics, _namesOf(subject).length) - opened;
    if (missing <= 0) return 0;
    var days = 0;
    for (
      var day = date;
      day.isBefore(exam!.subtract(const Duration(days: 1)));
      day = day.add(const Duration(days: 1))
    ) {
      if (capacity(day) > 0 && sittings[day]?.topic != partialTopic) days++;
    }
    if (days == 0) return 0;
    return (missing / days).ceil() - study.where(fresh).length;
  }

  /// Na emergência, coberta a cota do dia, a matéria pesada não passa da fatia.
  bool _heavyFull(DateTime date, List<_Unit> study, String subject) {
    if (!emergency || subject != heaviest) return false;
    if (_coverageDue(date, study) > 0) return false;
    final total =
        spent.values.fold(0, (a, b) => a + b) +
        study.fold(0, (sum, u) => sum + u.minutes);
    final mine =
        (spent[subject] ?? 0) +
        study
            .where((u) => u.subject == subject)
            .fold(0, (sum, u) => sum + u.minutes);
    return total > 0 && mine / total > target[subject]!;
  }

  /// Matéria da prova que ainda não apareceu recebe uma primeira dose enquanto
  /// se pode abrir conteúdo. Começa na metade do prazo, para o que mais pesa
  /// vir antes; sem data, depois de duas semanas. Na emergência, só as que
  /// têm mínimo: o resto pode ficar fora.
  bool _firstDoseDue(DateTime date, String subject, {required bool today}) =>
      !today &&
      lastSeen[subject] == null &&
      (!emergency || info[subject]!.part != null) &&
      _namesOf(subject).isNotEmpty &&
      !_noNewContent(date) &&
      date.difference(firstDay).inDays * 2 >=
          (preparation == null ? 28 : preparation! - noNew);

  bool _dataDrivenWeak(String subject) =>
      (inventory[subject]?.attempted ?? 0) >= 5 &&
      info[subject]!.gap >= weakThreshold;

  /// O quanto a matéria precisa do próximo bloco.
  double _need(_DayPlan plan, List<_Unit> study, String subject) {
    final total =
        spent.values.fold(0, (a, b) => a + b) +
        study.fold(0, (sum, u) => sum + u.preferred);
    final mine =
        (spent[subject] ?? 0) +
        study
            .where((u) => u.subject == subject)
            .fold(0, (sum, u) => sum + u.preferred);
    var need = target[subject]! * (total + usualPracticeBlock) - mine;
    if (info[subject]!.underMinimum && need > 0) need += usualPracticeBlock;
    final date = plan.date;
    final part = info[subject]!.part;
    final today = study.any((u) => u.subject == subject);
    final days = left(date);
    if (info[subject]!.strong &&
        !info[subject]!.ownMinimum &&
        (inventory[subject]?.attempted ?? 0) >= 10 &&
        !_idle(date, subject)) {
      need -= 90;
    }
    if (_dataDrivenWeak(subject) &&
        !today &&
        info[subject]!.kind == SubjectKind.procedure &&
        date.difference(lastSeen[subject] ?? firstDay).inDays >= 3) {
      need += 100;
    }
    if (!today &&
        days != null &&
        days <= shortDays &&
        priority.any((pair) {
          final last = memory[pair]?.last;
          return pair.$1 == subject &&
              last != null &&
              date.difference(last).inDays >= nearRetakeCap;
        })) {
      need += 100;
    }
    if (info[subject]!.core &&
        info[subject]!.underMinimum &&
        !today &&
        days != null &&
        days <= shortDays) {
      need += 110;
    }
    if (subject == heaviest && _coverageDue(date, study) > 0) need += 500;
    if (_firstDoseDue(date, subject, today: today)) need += 400;
    if (!today && days != null) {
      // Na reta final quem mais pesa entra todo dia; na última semana, quem
      // ainda tem tema prioritário sem volta.
      if (days <= lastStretchDays && subject == heaviest) need += 200;
      if (_namesOf(subject).keys.any(
        (key) =>
            memory.containsKey((subject, key)) &&
            _missingFinal(date, subject, key),
      )) {
        need += 40;
      }
    }
    // Parte com mínimo parada há quase o limite entra na frente.
    if (part != null &&
        date.difference(partLast[part] ?? firstDay).inDays >=
            idlePartDays - 5 &&
        !study.any((u) => info[u.subject]?.part == part)) {
      need += 300 + 50 * date.difference(partLast[part] ?? firstDay).inDays;
    }
    // Toda parte com mínimo tem dois contatos de questões por semana.
    if (part != null &&
        (partContacts[(part, weekOf(date))] ?? 0) < partWeeklyContacts &&
        !study.any((u) => info[u.subject]?.part == part) &&
        date.difference(firstDay).inDays % 7 >= 2) {
      need += 60;
    }
    // Quem sumiu por uma semana, ou nunca entrou nela, passa à frente.
    // A espera pesa mais a cada semana: o atraso é perdoado em [_steady] e, com
    // muitas matérias, a última da fila nunca teria vez.
    if (!today && _idle(date, subject)) {
      final since = lastSeen[subject] ?? studyStart!;
      need += 100 * (date.difference(since).inDays ~/ 7);
    } else if (!today &&
        lastSeen[subject] == null &&
        date.difference(firstDay).inDays >= 3) {
      need += 40;
    }
    // Conteúdo que não cabe mais se a matéria esperar a própria vez.
    if (!today && !_noNewContent(date)) {
      final unseen = info[subject]!.topics
          .where((t) => !memory.containsKey((subject, t.key)))
          .length;
      if (unseen > 0 && days != null && days - noNew <= 42) {
        var room = 0;
        for (var i = 0; i < days - noNew; i++) {
          room += capacity(date.add(Duration(days: i)));
        }
        if (unseen * 45 >= room * target[subject]! * 0.6) need += 30;
      }
    }
    return need;
  }

  // ---------------------------------------------------------------- tópicos

  final _namesCache = <String, Map<String, _Names>>{};

  /// Chave → nomes, na ordem de incidência; sem tópico com nome, o acervo da
  /// matéria inteira.
  Map<String, _Names> _namesOf(String subject) => _namesCache.putIfAbsent(
    subject,
    () {
      final reading =
          inventory[subject]?.topics[StudyActivity.theory] ?? const <String?>[];
      final practice =
          inventory[subject]?.topics[StudyActivity.questions] ??
          const <String?>[];
      final found = <String, _Names>{};
      for (final name in reading) {
        found[_key(name)] ??= (reading: name, practice: null);
      }
      for (final name in practice) {
        final key = _key(name);
        final same = found[key];
        found[key] = (
          // Leitura é autônoma: vale para qualquer tópico do banco.
          reading: same?.reading ?? (reading.isEmpty ? null : name),
          practice: name,
        );
      }
      // Leitura genérica (sem tópico) não soma quando há tópicos com nome.
      if (found.length > 1 && !practice.contains(null)) found.remove('');
      final order = [
        for (final topic in info[subject]!.topics)
          if (found.containsKey(topic.key)) topic.key,
      ];
      return {
        for (final key in order) key: found[key]!,
        for (final MapEntry(:key, :value) in found.entries)
          if (!order.contains(key)) key: value,
      };
    },
  );

  bool _hasQuestions(String subject, String key) {
    final names = _namesOf(subject)[key];
    return names != null &&
        (inventory[subject]?.topics[StudyActivity.questions]?.contains(
              names.practice,
            ) ??
            false);
  }

  bool _hasReading(String subject) =>
      inventory[subject]?.topics[StudyActivity.theory]?.isNotEmpty ?? false;

  String? _card(String subject, String key) => inventory[subject]
      ?.topics[StudyActivity.flashcards]
      ?.where((name) => _key(name) == key)
      .firstOrNull;

  double _priorityOf(String subject, String key) =>
      info[subject]!.topics.where((t) => t.key == key).firstOrNull?.priority ??
      info[subject]!.priority;

  SubjectKind _kindOf(String subject, String key) {
    final names = _namesOf(subject)[key];
    final name = names?.reading ?? names?.practice;
    if (name == null) return info[subject]!.kind;
    return inventory[subject]?.topicKinds[name] ??
        topicKind(info[subject]!.kind, name);
  }

  bool _hasAuthors(String key) => key.split(' ').any(_authors.contains);

  bool _usedToday(
    _DayPlan plan,
    Iterable<_Unit> units,
    String subject,
    String key,
  ) =>
      plan.blocks.any((b) => b.subjectKey == subject && _key(b.topic) == key) ||
      units.any((u) => u.subject == subject && _key(u.content.$3) == key);

  /// Data da próxima volta; nulo para quem ainda não foi visto.
  DateTime? _due(String subject, String key) {
    final state = memory[(subject, key)];
    if (state == null) return null;
    final last = state.last;
    if (last == null) return firstDay;
    return last.add(Duration(days: retakeInterval(state.contacts, left(last))));
  }

  /// Tópico prioritário sem contato na reta final.
  bool _missingFinal(DateTime date, String subject, String key) {
    final days = left(date);
    if (days == null || days > 7 || !priority.contains((subject, key))) {
      return false;
    }
    final last = memory[(subject, key)]?.last;
    return last == null || exam!.difference(last).inDays > (days <= 3 ? 3 : 7);
  }

  /// A retomada de 1 a 2 dias de um tópico aberto, da maior prioridade para a
  /// menor.
  _Unit? _firstRetake(
    _DayPlan plan,
    List<String> order,
    List<_Unit> units,
    DayRules rules,
    int open,
  ) {
    final subjects = {
      for (final unit in units)
        if (!unit.whole) unit.subject,
    };
    final found = <(String, String, double)>[];
    for (final subject in order) {
      if (subjects.length >= rules.subjects && !subjects.contains(subject)) {
        continue;
      }
      if (_today(plan, units, subject) + minPracticeBlock > maxSubjectPerDay) {
        continue;
      }
      for (final key in _namesOf(subject).keys) {
        final state = memory[(subject, key)];
        final first = state?.first;
        if (first == null || state!.contacts != 1) continue;
        final age = plan.date.difference(first).inDays;
        if (age < 1 || age > 3 || _usedToday(plan, units, subject, key)) {
          continue;
        }
        found.add((subject, key, _priorityOf(subject, key)));
      }
    }
    found.sort((a, b) => b.$3.compareTo(a.$3));
    for (final (subject, key, _) in found) {
      final unit = _again(plan, units, subject, key);
      if (unit != null && unit.low <= open) return unit;
    }
    return null;
  }

  /// O próximo estudo da matéria: retomada vencida, tópico novo por incidência
  /// ou o visto há mais tempo.
  List<_Unit> _unitsFor(
    _DayPlan plan,
    List<_Unit> study,
    String subject,
    int open,
    int slots,
  ) {
    final date = plan.date;
    final keys = [
      for (final key in _namesOf(subject).keys)
        if (!_usedToday(plan, study, subject, key)) key,
    ];
    final due = [
      for (final key in keys)
        if (_due(subject, key) case final next? when !next.isAfter(date)) key,
    ];
    final urgent = [
      for (final key in keys)
        if (memory.containsKey((subject, key)) &&
            _missingFinal(date, subject, key))
          key,
    ];
    final days = left(date);
    // Com questões no acervo, habilidade só se treina e, nas duas últimas
    // semanas, ninguém abre leitura solta.
    final drilled =
        (info[subject]!.kind == SubjectKind.skill ||
            days != null && days <= lateTheoryDays) &&
        _namesOf(subject).values.any((names) => names.practice != null);
    final unseen = [
      for (final key in keys)
        if (!memory.containsKey((subject, key)) &&
            (!drilled || _hasQuestions(subject, key)))
          key,
    ];
    final opening =
        !_noNewContent(date) && (days == null || days > 1) && unseen.isNotEmpty;
    List<_Unit> again(Iterable<String> options) {
      for (final key in options) {
        final unit = _again(plan, study, subject, key);
        if (unit != null && unit.low <= open) return [unit];
      }
      return const [];
    }

    final overdue =
        due.where((key) {
          final last = memory[(subject, key)]?.last;
          return priority.contains((subject, key)) &&
              last != null &&
              date.difference(last).inDays >= nearRetakeCap;
        }).toList()..sort(
          (a, b) => memory[(subject, a)]!.last!.compareTo(
            memory[(subject, b)]!.last!,
          ),
        );
    if (overdue.isNotEmpty &&
        !emergency &&
        (!opening ||
            date.difference(memory[(subject, overdue.first)]!.last!).inDays >=
                    10 &&
                !study.any((u) => u.subject == subject))) {
      final retest = again(overdue);
      if (retest.isNotEmpty) return retest;
    }
    // Em dia curto, não se abre outro tema com voltas em aberto na matéria:
    // com um bloco por dia, eles nunca mais seriam vistos.
    if (!emergency && dayRules(plan.available).subjects <= 2) {
      final first = again([
        for (final key in due)
          if (memory[(subject, key)]!.contacts == 1) key,
      ]);
      if (first.isNotEmpty) return first;
    }
    // Na emergência, a cota de temas novos vem antes de qualquer volta.
    final covering = subject == heaviest && _coverageDue(date, study) > 0;
    // Tema prioritário nunca visto passa à frente da volta de fim de prazo.
    final pending =
        opening &&
        priority.contains((subject, unseen.first)) &&
        !study.any((u) => u.subject == subject);
    if (opening && (covering || pending)) {
      final found = _opening(plan, subject, unseen.first, open, slots);
      if (found.isNotEmpty) return found;
    }
    // Na última semana a volta que falta é curta, para caberem todas.
    for (final key in urgent) {
      final unit = _again(plan, study, subject, key, brief: true);
      if (unit != null && unit.low <= open) return [unit];
    }
    List<_Unit> found;
    // Cobrir vem antes de repetir; com um tópico novo já no dia, a matéria
    // alterna com uma volta vencida.
    final openedToday = study.any(
      (u) =>
          u.subject == subject &&
          !memory.containsKey((subject, _key(u.content.$3))),
    );
    if (opening && openedToday) {
      found = again(due);
      if (found.isNotEmpty) return found;
    }
    if (opening) {
      found = _opening(plan, subject, unseen.first, open, slots);
      if (found.isNotEmpty) return found;
    }
    found = again(due);
    if (found.isNotEmpty) return found;
    // Enquanto há tópico a abrir, não se repete fora da retomada.
    if (opening) return const [];
    final seen = [
      for (final key in keys)
        if (memory.containsKey((subject, key))) key,
    ];
    DateTime last(String key) =>
        memory[(subject, key)]!.last ?? DateTime.utc(1);
    seen.sort((a, b) {
      final order = last(a).compareTo(last(b));
      return order == 0
          ? _priorityOf(subject, b).compareTo(_priorityOf(subject, a))
          : order;
    });
    return again(seen);
  }

  /// Primeiro contato: a proporção de teoria depende do nível.
  List<_Unit> _opening(
    _DayPlan plan,
    String subject,
    String key,
    int open,
    int slots,
  ) {
    final value = info[subject]!;
    final names = _namesOf(subject)[key]!;
    final kind = _kindOf(subject, key);
    final level = goal.levels[subject]!;
    final weak =
        !value.strong &&
        (level == SubjectLevel.never || level == SubjectLevel.hard);
    final days = left(plan.date);
    final practice = _hasQuestions(subject, key);
    final reading =
        _hasReading(subject) &&
        (days == null || days > lateTheoryDays) &&
        strategy.focus != StudyFocus.finalReview &&
        (strategy.focus != StudyFocus.questions ||
            kind == SubjectKind.procedure);
    final authors = _hasAuthors(key);
    final why = _why(subject, key, opening: true);
    final priority = _priorityOf(subject, key);

    _Unit theory({bool alone = false}) {
      final cap = kind == SubjectKind.law
          ? maxLawTheoryBlock
          : alone
          ? maxTheoryBlock
          : 30;
      final text =
          '${theoryReason(kind, authors: authors)}${why.isEmpty ? '' : '. $why'}';
      return _Unit(
        _Rank.theory,
        _contentFor(subject, StudyActivity.theory, names.reading),
        low: alone ? minPracticeBlock : minTheoryBlock,
        preferred: alone ? min(cap, 35) : usualTheoryBlock,
        high: cap,
        reason: (_) => text,
        difficulty: value.gap,
        priority: priority,
      );
    }

    _Unit questions(String detail, {bool after = false}) => _Unit(
      after ? _Rank.theory : _Rank.study,
      _contentFor(subject, StudyActivity.questions, names.practice),
      low: emergency || after || open < minPracticeBlock
          ? shortPracticeBlock
          : minPracticeBlock,
      preferred: emergency ? minPracticeBlock : usualPracticeBlock,
      high: maxPracticeBlock,
      reason: (minutes) => questionsReason(minutes, detail, why: why),
      difficulty: value.gap,
      priority: priority,
    );

    if (!practice) {
      return _hasReading(subject) &&
              (days == null || days > lastStretchDays) &&
              open >= (_tiny(plan.date) ? minTheoryBlock : minPracticeBlock)
          ? [theory(alone: open >= minPracticeBlock)]
          : const [];
    }
    if (weak && reading && kind != SubjectKind.skill) {
      const pair = minTheoryBlock + shortPracticeBlock;
      // Dia que nunca comporta o par: teoria hoje, questões na volta de amanhã.
      if (capacity(plan.date) < pair && open >= minTheoryBlock) {
        return [theory(alone: open >= minPracticeBlock)];
      }
      // Base fraca começa pela teoria: sem espaço para o par, fica para depois.
      if (slots < 2 || open < pair) {
        return const [];
      }
      return [
        theory(),
        questions(
          kind == SubjectKind.procedure
              ? 'refaça o passo a passo e ${practiceHint(kind)}'
              : practiceHint(kind, authors: authors),
          after: true,
        ),
      ];
    }
    if (open < shortPracticeBlock) return const [];
    final errors =
        !value.strong && kind != SubjectKind.skill && _hasReading(subject);
    return [
      questions(
        errors
            ? errorsHint(kind, authors: authors)
            : practiceHint(kind, authors: authors),
      ),
    ];
  }

  /// Dia menor que um bloco normal: vale o bloco curto, senão quem só tem 20
  /// minutos ficaria sem plano.
  bool _tiny(DateTime date) => capacity(date) < minPracticeBlock;

  /// Volta a um tópico visto, sempre puxando da memória.
  _Unit? _again(
    _DayPlan plan,
    List<_Unit> study,
    String subject,
    String key, {
    bool brief = false,
  }) {
    final value = info[subject]!;
    final names = _namesOf(subject)[key];
    if (names == null) return null;
    final kind = _kindOf(subject, key);
    final state = memory[(subject, key)]!;
    final practice = _hasQuestions(subject, key);
    final card = _card(subject, key);
    final recall =
        strategy.spacedReview &&
        kind != SubjectKind.skill &&
        (kind != SubjectKind.procedure || card != null);
    final heavy = target[subject]! >= 0.2;
    // Matéria de peso começa a volta com questões; as demais, de memória.
    final turn = state.contacts.isOdd == heavy;
    final part = value.part;
    final needsPractice =
        part != null &&
        plan.date.difference(partLast[part] ?? firstDay).inDays >=
            idlePartDays - 5;
    final asRecall =
        recall && !(practice && needsPractice) && (!practice || !turn || brief);
    final why = _why(subject, key);
    final priority = _priorityOf(subject, key);
    if (asRecall) {
      final activity = card != null
          ? StudyActivity.flashcards
          : StudyActivity.review;
      final text = card == null
          ? reviewReason
          : switch (kind) {
              SubjectKind.law => lawCardsReason,
              SubjectKind.procedure => formulaCardsReason,
              _ => flashcardReason,
            };
      return _Unit(
        _Rank.recall,
        _contentFor(subject, activity, card ?? names.reading ?? names.practice),
        low: minReviewBlock,
        high: maxReviewBlock,
        reason: (_) => why.isEmpty ? text : '$text. $why',
        difficulty: value.gap,
        priority: priority,
      );
    }
    if (!practice) {
      // Só há leitura: sem acervo para treinar.
      if (!_hasReading(subject) ||
          (left(plan.date) ?? 99) <= lastStretchDays ||
          strategy.spacedReview ||
          kind == SubjectKind.skill) {
        return null;
      }
      return _Unit(
        _Rank.study,
        _contentFor(subject, StudyActivity.theory, names.reading),
        low: _tiny(plan.date) ? minTheoryBlock : minPracticeBlock,
        high: kind == SubjectKind.law ? maxLawTheoryBlock : maxTheoryBlock,
        reason: (_) => theoryReason(kind),
        difficulty: value.gap,
        priority: priority,
      );
    }
    final seen = _namesOf(subject).keys
        .where((k) => memory.containsKey((subject, k)))
        .length;
    final first = state.first;
    final age = first == null ? 0 : plan.date.difference(first).inDays;
    final ago = state.last == null
        ? 'o que já praticou'
        : switch (plan.date.difference(state.last!).inDays) {
            <= 1 => 'o que viu ontem',
            final days => 'o que viu há $days dias',
          };
    final days = left(plan.date);
    final detail =
        kind == SubjectKind.procedure && seen >= 2 && state.contacts >= 2
        ? mixedReason
        : days != null && days <= lastStretchDays
        ? 'sem consulta, ${practiceHint(kind, authors: _hasAuthors(key))}'
        : age <= 3
        ? 'retome sem consultar $ago'
        : 'retome $ago; ${practiceHint(kind, authors: _hasAuthors(key))}';
    return _Unit(
      _Rank.study,
      _contentFor(subject, StudyActivity.questions, names.practice),
      low: state.contacts == 1 && !heavy || _tiny(plan.date)
          ? shortPracticeBlock
          : minPracticeBlock,
      preferred: heavy ? usualPracticeBlock : minPracticeBlock,
      high: maxPracticeBlock,
      reason: (minutes) => questionsReason(minutes, detail, why: why),
      difficulty: value.gap,
      priority: priority,
    );
  }

  /// Revisão de um tópico sem erros abre a mesma matéria das questões.
  _Content _contentFor(String subject, StudyActivity activity, String? name) {
    final keys = inventory[subject]?.contentKeys;
    var id = keys?[(activity, name)];
    if (id == null && _isRecall(activity)) {
      id = keys?[(StudyActivity.questions, name)];
    }
    return (subject, activity, name, id);
  }

  // ----------------------------------------------------------------- motivos

  /// Nome curto, sem os exemplos entre parênteses.
  String _title(String subject, String key) {
    final names = _namesOf(subject)[key];
    final name = names?.practice ?? names?.reading;
    return name == null ? 'nesta matéria' : name.split(' (').first;
  }

  /// O dado do aluno sobre o tópico. No primeiro contato ([opening]) vale
  /// também o da matéria e o peso na nota.
  String _why(String subject, String key, {bool opening = false}) {
    final source = inventory[subject];
    final value = info[subject]!;
    final assessment = source?.assessment;
    final label = assessment?.diagnostic ?? true
        ? 'no diagnóstico'
        : 'no simulado';
    Map<String, (int, int)> byKey(Map<String, (int, int)> results) => {
      for (final MapEntry(key: name, value: result) in results.entries)
        if (result.$1 > 0) fold(name): result,
    };
    final assessed = byKey(assessment?.topics ?? const {});
    final answered = byKey(source?.topicResults ?? const {});
    final results = {
      for (final entry in answered.entries)
        if (entry.value.$1 >= 5) entry.key: entry.value,
      ...assessed,
    };
    if (results[key] case (final tried, final hits)) {
      final rate = hits / tried;
      if (tried < 10) {
        final origin = assessed.containsKey(key) ? label : 'nas suas respostas';
        return '${_title(subject, key)}: $hits de $tried, estimativa inicial $origin. Confirme com novas questões';
      }
      if (results.length > 1 &&
          rate < 0.6 &&
          results.values.every((r) => r.$2 / r.$1 >= rate)) {
        return '${_title(subject, key)}: ${(rate * 100).round()}% de acerto, '
            'o mais baixo da matéria';
      }
      final where = assessed.containsKey(key) ? label : 'nas suas respostas';
      return 'Você errou ${tried - hits} de $tried em '
          '${_title(subject, key)} $where';
    }
    if (!opening) return '';
    String? data;
    if (assessment != null && assessment.attempted > 0) {
      final name = source?.name?.split(' (').first;
      data =
          'Você errou ${assessment.attempted - assessment.correct} de '
          '${assessment.attempted} '
          '${name == null ? 'nesta matéria' : 'em $name'} $label';
    } else if ((source?.attempted ?? 0) >= 10) {
      data =
          'Você acerta '
          '${(source!.correct * 100 / source.attempted).round()}% aqui';
    }
    final weight = _weightText(subject);
    if (data == null) return weight;
    // O peso só repete ao lado do dado quando é oficial e decide a prova.
    return value.core && !value.estimated
        ? '$data; ${weight.toLowerCase()}'
        : data;
  }

  String _weightText(String subject) {
    final value = info[subject]!;
    final share = value.examShare;
    final part = value.examPart;
    if (value.estimated && part != null) {
      final facts = [
        if (part.questions case final n?) '$n questões',
        if (part.share case final s?) '${(s * 100).round()}% da nota',
      ];
      return 'Faz parte de ${part.name}'
          '${facts.isEmpty ? '' : ' (${facts.join(', ')})'}; '
          'nº por matéria estimado';
    }
    if (value.estimated) return 'Nº de questões por matéria não informado';
    if (share != null) return 'Vale ${shareText(share)}';
    return switch (goal.levels[subject]!) {
      SubjectLevel.never => 'Você está começando nesta matéria',
      SubjectLevel.hard => 'Matéria difícil para você',
      SubjectLevel.medium => 'Dá para subir seu nível',
      SubjectLevel.easy => 'Um contato mantém o que você sabe',
    };
  }

  // ------------------------------------------------- reforço, véspera, outros

  /// Com dados, o pior tópico da matéria que mais perde pontos; sem eles, um
  /// espaço a definir pelo próximo resultado.
  _Unit? _wildcard(_DayPlan plan) {
    String? worst;
    var loss = 0.0;
    for (final MapEntry(:key, :value) in info.entries) {
      final source = inventory[key];
      if (source == null ||
          source.assessment == null && source.attempted < 10) {
        continue;
      }
      final found = value.weight * value.gap;
      if (found > loss) (worst, loss) = (key, found);
    }
    if (worst == null) {
      return _Unit.fixed(
        _Rank.wildcard,
        (wholeExamKey, StudyActivity.review, wildcardTopic, null),
        wildcardBlock,
        wildcardReason,
      );
    }
    final source = inventory[worst]!;
    final results = {
      for (final entry in source.topicResults.entries)
        fold(entry.key): entry.value,
      for (final entry
          in source.assessment?.topics.entries ??
              const <MapEntry<String, (int, int)>>[])
        fold(entry.key): entry.value,
    };
    double rate(String key) => switch (results[key]) {
      (final tried, final hits) when tried > 0 => hits / tried,
      _ => 1,
    };
    final keys = [
      for (final key in _namesOf(worst).keys)
        if (memory.containsKey((worst, key)) &&
            _hasQuestions(worst, key) &&
            memory[(worst, key)]!.last != plan.date)
          key,
    ]..sort((a, b) => rate(a).compareTo(rate(b)));
    if (keys.isEmpty) return null;
    final why = _why(worst, keys.first);
    return _Unit(
      _Rank.wildcard,
      _contentFor(
        worst,
        StudyActivity.questions,
        _namesOf(worst)[keys.first]!.practice,
      ),
      low: wildcardBlock,
      high: wildcardBlock,
      reason: (minutes) =>
          'Reforço: ${questionsReason(minutes, 'em um tema que precisa de prática')}. '
          '$why',
    );
  }

  /// Só memória, esqueleto da redação e logística.
  void _eve(_DayPlan plan, List<String> order, List<_Unit> units, int free) {
    if (free < minReviewBlock) return;
    final studied =
        [
          for (final subject in order)
            for (final key in _namesOf(subject).keys)
              if (memory[(subject, key)] != null &&
                  (memory[(subject, key)]!.last?.isBefore(plan.date) ?? true))
                (subject, key, _priorityOf(subject, key)),
        ]..sort((a, b) {
          int missing((String, String, double) item) =>
              _missingFinal(plan.date, item.$1, item.$2) ? 0 : 1;
          final order = missing(a).compareTo(missing(b));
          return order == 0 ? b.$3.compareTo(a.$3) : order;
        });
    int rest() => free - units.fold(0, (sum, u) => sum + u.minutes);
    void add(
      _Rank rank,
      _Content content,
      int length,
      String reason, {
      int minimum = minReviewBlock,
    }) {
      final fit = min(length, _floor5(rest()));
      if (fit >= minimum &&
          units.length < dayRules(plan.available).activities) {
        units.add(_Unit.fixed(rank, content, fit, reason));
      }
    }

    add(
      _Rank.strategy,
      (wholeExamKey, StudyActivity.strategy, logisticsTopic, null),
      15,
      logisticsReason,
      minimum: 15,
    );
    if (goal.essay == true && themes().isNotEmpty) {
      add(
        _Rank.rubric,
        (wholeExamKey, StudyActivity.rubric, skeletonTopic, null),
        essays.isEmpty || emergency ? 20 : 25,
        skeletonReason,
        minimum: 20,
      );
    }
    // Cartões (ou escrita de memória) da matéria pesada.
    final cards = <_Unit>[];
    for (final (subject, key, _) in studied) {
      if (cards.length >= (free >= 100 ? (emergency ? 5 : 3) : 2)) break;
      // Só cartões da matéria pesada na véspera.
      if (subject != heaviest) continue;
      final kind = _kindOf(subject, key);
      if (kind == SubjectKind.skill) continue;
      final card = _card(subject, key);
      if (kind == SubjectKind.procedure && card == null) continue;
      final names = _namesOf(subject)[key]!;
      cards.add(
        _Unit.fixed(
          _Rank.recall,
          _contentFor(
            subject,
            card == null ? StudyActivity.review : StudyActivity.flashcards,
            card ?? names.reading ?? names.practice,
          ),
          maxReviewBlock,
          kind == SubjectKind.procedure ? formulaCardsReason : examEveReason,
        ),
      );
    }
    for (final unit in cards) {
      if (rest() - unit.minutes < minReviewBlock ||
          units.length + 1 >= dayRules(plan.available).activities) {
        break;
      }
      units.add(unit);
    }
    final notebook = _floor5(min(rest(), maxNotebookBlock));
    if (strategy.spacedReview && notebook >= minReviewBlock) {
      add(
        _Rank.notebook,
        (wholeExamKey, StudyActivity.review, notebookTopic, null),
        notebook,
        notebookReason,
      );
    }
  }

  void _reviewOnly(
    _DayPlan plan,
    List<String> order,
    List<_Unit> units,
    int free,
    int slots,
  ) {
    final items = <_Unit>[];
    for (final subject in order) {
      final source = inventory[subject];
      if (source == null) continue;
      final skill = info[subject]!.kind == SubjectKind.skill;
      final found = <(StudyActivity, String?)>[
        for (final topic
            in source.topics[StudyActivity.review] ?? const <String?>[])
          (StudyActivity.review, topic),
        if (!skill && strategy.spacedReview)
          for (final topic in source.spacedReviewTopics)
            (StudyActivity.review, topic),
        if (!skill)
          for (final topic
              in source.topics[StudyActivity.flashcards] ?? const <String?>[])
            (StudyActivity.flashcards, topic),
      ];
      for (final (activity, topic) in found) {
        if (_usedToday(plan, items, subject, _key(topic))) continue;
        items.add(
          _Unit(
            _Rank.recall,
            _contentFor(subject, activity, topic),
            low: minReviewBlock,
            high: maxReviewBlock,
            reason: (_) => activity == StudyActivity.flashcards
                ? flashcardReason
                : reviewReason,
          ),
        );
      }
    }
    var room = free;
    for (final item in items) {
      if (units.length >= slots || room < minReviewBlock) break;
      item.minutes = min(maxReviewBlock, _floor5(room));
      room -= item.minutes;
      units.add(item);
    }
  }

  /// Em prazo curto, o dia de folga ganha um bloco que o aluno faz se quiser.
  void _optional(_DayPlan plan, List<String> order) {
    final date = plan.date;
    if (reviewOnly ||
        optionalSeen ||
        preparation == null ||
        preparation! > shortEssayDays ||
        preparation! < 3 ||
        availableOn(date) > 0 ||
        paused(date) ||
        !date.isBefore(exam!) ||
        plan.blocks.isNotEmpty) {
      return;
    }
    final subjects = order.toList()
      ..sort((a, b) => info[b]!.priority.compareTo(info[a]!.priority));
    for (final subject in subjects) {
      final keys = _namesOf(subject).keys
          .where((key) => _hasQuestions(subject, key));
      if (keys.isEmpty) continue;
      final key = keys.first;
      final names = _namesOf(subject)[key]!;
      final (_, activity, topic, id) = _contentFor(
        subject,
        StudyActivity.questions,
        names.practice,
      );
      plan.blocks.add(
        StudyCalendarBlock(
          date: date,
          startMinute: 0,
          minutes: optionalBlock,
          subjectKey: subject,
          activity: activity,
          topic: topic,
          contentId: id,
          reason:
              '$optionalPrefix'
              '${questionsReason(optionalBlock, 'adiante o que mais pesa')}',
        ),
      );
      optionalSeen = true;
      return;
    }
  }

  /// Datas que o aluno pausou.
  bool Function(DateTime) paused = (_) => false;

  /// Ordena o dia e encaixa os blocos nos horários livres.
  void _place(_DayPlan plan, List<_Unit> units) {
    final days = left(plan.date);
    final closing = days != null && days <= lastStretchDays;
    final indexed = units.indexed.toList()
      ..sort((a, b) {
        final (x, y) = (a.$2, b.$2);
        bool studies(_Unit u) =>
            u.rank == _Rank.study || u.rank == _Rank.recall;
        // Na reta final, a prioridade manda; antes, o mais difícil primeiro.
        if (studies(x) && studies(y)) {
          var order = closing
              ? info[y.subject]!.priority.compareTo(info[x.subject]!.priority)
              : x.rank.index.compareTo(y.rank.index);
          if (order == 0) order = y.difficulty.compareTo(x.difficulty);
          if (order == 0) order = y.priority.compareTo(x.priority);
          return order == 0 ? a.$1.compareTo(b.$1) : order;
        }
        final order = x.rank.index.compareTo(y.rank.index);
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    for (final (_, unit) in indexed) {
      var length = min(unit.minutes, _floor5(plan.largestGap));
      // Reservas partem o dia: o bloco encolhe até o mínimo do tipo.
      while (length >= unit.low &&
          !plan.place(unit.content, length, unit.reason(length))) {
        length -= 5;
      }
    }
    if (plan.blocks.isEmpty &&
        plan.free > 0 &&
        capacity(plan.date) > 0 &&
        capacity(plan.date) < minPracticeBlock &&
        goal.levels.keys.any((s) => _namesOf(s).isNotEmpty)) {
      plan.issue(CalendarIssueKind.insufficientTime, minutes: plan.free);
    }
  }

  // ------------------------------------------------------------------ avisos

  /// Tópicos das matérias de peso que não chegam antes dos dias sem conteúdo
  /// novo.
  void reportCoverage(_DayPlan last) {
    if (exam == null) return;
    var minutes = 0;
    for (
      var date = last.date.add(const Duration(days: 1));
      date.isBefore(exam!.subtract(Duration(days: noNew)));
      date = date.add(const Duration(days: 1))
    ) {
      minutes += capacity(date);
    }
    for (final MapEntry(key: subject, :value) in info.entries) {
      if (value.weight < 1 / info.length - 1e-9) continue;
      final missing = [
        for (final key in _namesOf(subject).keys)
          if (key.isNotEmpty && !memory.containsKey((subject, key))) key,
      ];
      final fits = (value.target * minutes * 0.7 / usualPracticeBlock).floor();
      for (final key in missing.skip(fits)) {
        last.issue(
          CalendarIssueKind.uncoveredTopic,
          subject: subject,
          topic: _title(subject, key),
        );
      }
    }
  }

  /// Avisa o plano de emergência e o conteúdo que não cabe até a prova.
  void reportLimits(_DayPlan first) {
    if (exam == null || !first.date.isBefore(exam!)) return;
    if (emergency) first.issue(CalendarIssueKind.emergency);
    var available = 0;
    for (
      var date = start;
      date.isBefore(exam!);
      date = date.add(const Duration(days: 1))
    ) {
      available += studyBudget(availableOn(date));
    }
    var unseen = 0;
    for (final subject in goal.levels.keys) {
      unseen += _namesOf(subject).keys
          .where((k) => k.isNotEmpty && memory[(subject, k)] == null)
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
