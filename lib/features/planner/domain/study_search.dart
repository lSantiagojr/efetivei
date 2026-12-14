part of 'study_calendar.dart';

/// Busca local sobre a semana montada pelo guloso: mover, trocar, redimensionar
/// e substituir tópico ou atividade. Só entra o que aumenta a nota de
/// `plan_audit` sem quebrar regra dura nem piorar as garantias do guloso. A
/// ordem dos movimentos vem de uma semente fixa: a mesma entrada dá o mesmo
/// plano.
const _searchSeed = 7;

/// Teto de avaliações por semana, para o app continuar respondendo.
const _maxEvaluations = 1200;

/// Dias de histórico que ainda pesam nas fatias e na mistura durante a busca.
const _searchWindow = Duration(days: 14);

final class _Slot {
  const _Slot(
    this.content, [
    this.minutes = 0,
    this.reason = reviewReason,
    this.fixed = false,
  ]);

  final _Content content;
  final int minutes;
  final String reason;

  /// Simulado, redação, correção e contato de matéria parada não mudam.
  final bool fixed;

  String get subject => content.$1;
  StudyActivity get activity => content.$2;
  bool get whole =>
      subject == wholeExamKey ||
      activity == StudyActivity.mockExam ||
      activity == StudyActivity.essay;
  bool get recall => !whole && _isRecall(activity);
  String get key => _key(content.$3);

  _Slot sized(int value) => _Slot(content, value, reason, fixed);
}

/// Um dia que a busca pode mexer e os limites que o guloso deixou nele.
final class _SearchDay {
  _SearchDay(this.plan, this.allowed, List<_Slot> slots)
    : budget = studyBudget(plan.available),
      subjects = {
        for (final slot in slots)
          if (!slot.whole) slot.subject,
      },
      mains = slots.where((s) => !s.recall).length,
      mainSubjects = {
        for (final slot in slots)
          if (!slot.whole && !slot.recall) slot.subject,
      }.length,
      total = slots.fold(0, (sum, s) => sum + s.minutes);

  final _DayPlan plan;
  final List<String> allowed;
  final int budget, mains, mainSubjects, total;
  final Set<String> subjects;

  bool get short => budget < _shortDayLimit;
}

typedef _Move = Map<int, List<_Slot>> Function();

final class _Search {
  _Search(
    this.week,
    this.profile,
    this.history,
    List<_DayPlan> plans,
    Map<DateTime, List<String>> allowed,
    this.end,
  ) {
    for (final plan in plans) {
      final date = plan.date;
      final left = week._daysToExam(date);
      final slots = [
        for (final block in plan.blocks)
          _Slot(
            _content(block),
            block.minutes,
            block.reason ?? reviewReason,
            block.subjectKey == wholeExamKey ||
                week.floored.contains((date, _content(block))),
          ),
      ];
      // Reservas, véspera e dia sem agenda ficam como estão.
      final mutable =
          allowed.containsKey(date) &&
          (left == null || left > 1) &&
          plan.blocks.every((b) => b.state == CalendarBlockState.planned);
      days.add(_SearchDay(plan, allowed[date] ?? const [], slots));
      current.add(slots);
      if (mutable) open.add(days.length - 1);
    }
  }

  final _Week week;
  final StudyProfile profile;
  final List<StudyCalendarBlock> history;
  final DateTime end;
  final days = <_SearchDay>[];
  final open = <int>[];
  final current = <List<_Slot>>[];

  /// Tópicos estudados antes da janela e quando foi o último contato.
  final seen = <(String, String), DateTime>{};
  final first = <(String, String), DateTime>{};

  final _blocks = <List<StudyCalendarBlock>>[];
  final _prefix = <AuditLedger>[];
  late PlanAudit _best;
  late int _lateNew, _unread, _minimum;
  late final PlanAudit _start;

  void run() {
    if (open.isEmpty) return;
    for (final subject in week.goal.levels.keys) {
      for (final topic
          in week.inventory[subject]?.studiedTopics ?? const <String>[]) {
        seen[(subject, _key(topic))] = DateTime.utc(1);
      }
    }
    final past = history.toList()..sort((a, b) => a.date.compareTo(b.date));
    for (final block in past) {
      if (_isWholeExam(block)) continue;
      final key = (block.subjectKey, _key(block.topic));
      if (!_isRecall(block.activity)) first.putIfAbsent(key, () => block.date);
      seen[key] = block.date;
    }
    _prefix.add(_ledger(past));
    for (var i = 0; i < days.length; i++) {
      _blocks.add(_build(i, current[i]));
      _prefix.add(
        _prefix[i].copy()..add(days[i].plan.date, _available(i), _blocks[i]),
      );
    }
    _best = _start = _prefix.last.finish();
    // O tempo estudado não encolhe abaixo do orçamento para melhorar o resto.
    _minimum = min(_sum(current), days.fold(0, (sum, day) => sum + day.budget));
    _lateNew = _countLateNew(current);
    _unread = _countUnread(current);
    _climb();
    _write();
  }

  AuditLedger _ledger(List<StudyCalendarBlock> past) {
    final exam = week.goal.examDate;
    int before(DateTime date) => profile.availableOn(date, examDate: exam);
    final context = AuditContext(
      goal: week.goal,
      profile: profile,
      inventory: week.inventory,
      firstDay: week.firstDay,
      lastDay: end.subtract(const Duration(days: 1)),
      availableOn: (date) =>
          date.isBefore(week.start) ? before(date) : week.availableOn(date),
      targets: week.target,
    );
    final ledger = AuditLedger(context);
    final recent = week.start.subtract(_searchWindow);
    final byDate = <DateTime, List<StudyCalendarBlock>>{};
    for (final block in past) {
      (byDate[block.date] ??= []).add(block);
    }
    for (final MapEntry(key: date, value: blocks) in byDate.entries) {
      ledger.add(date, before(date), blocks, counted: !date.isBefore(recent));
    }
    return ledger;
  }

  int _available(int i) => days[i].plan.available;

  List<StudyCalendarBlock> _build(int i, List<_Slot> slots) {
    final plan = days[i].plan;
    // Dia com reservas não muda: os blocos já têm horário.
    if (!open.contains(i)) return plan.blocks;
    var minute = 0;
    return [
      for (final slot in slots)
        StudyCalendarBlock(
          date: plan.date,
          startMinute: (minute += slot.minutes) - slot.minutes,
          minutes: slot.minutes,
          subjectKey: slot.subject,
          activity: slot.activity,
          topic: slot.content.$3,
          contentId: slot.content.$4,
          reason: slot.reason,
        ),
    ];
  }

  void _climb() {
    final random = Random(_searchSeed);
    var evaluations = 0;
    var improved = true;
    while (improved && evaluations < _maxEvaluations) {
      improved = false;
      final moves = _moves()..shuffle(random);
      for (final move in moves) {
        if (evaluations >= _maxEvaluations) break;
        final changes = _prepare(move());
        if (changes == null) continue;
        evaluations++;
        if (_accept(changes)) {
          improved = true;
          break;
        }
      }
    }
  }

  /// Redimensiona os dias mexidos e descarta o que foge dos limites.
  Map<int, List<_Slot>>? _prepare(Map<int, List<_Slot>> changes) {
    for (final i in changes.keys.toList()) {
      if (!open.contains(i)) return null;
      final sized = _fill(days[i], changes[i]!);
      if (sized == null || !_valid(days[i], sized)) return null;
      changes[i] = sized;
    }
    return changes;
  }

  bool _accept(Map<int, List<_Slot>> changes) {
    final from = changes.keys.reduce(min);
    final blocks = [
      for (var i = 0; i < days.length; i++)
        if (changes[i] case final slots?) _build(i, slots) else _blocks[i],
    ];
    var ledger = _prefix[from];
    final prefix = <AuditLedger>[];
    for (var i = from; i < days.length; i++) {
      ledger = ledger.copy()..add(days[i].plan.date, _available(i), blocks[i]);
      prefix.add(ledger);
    }
    final audit = ledger.finish();
    if (audit.score <= _best.score + 0.01 ||
        audit.violations.length > _start.violations.length ||
        audit.missingRetakes > _start.missingRetakes ||
        audit.repeats > _start.repeats ||
        audit.coreSeen < _start.coreSeen) {
      return false;
    }
    final slots = [
      for (var i = 0; i < days.length; i++) changes[i] ?? current[i],
    ];
    if (_sum(slots) < _minimum ||
        _countLateNew(slots) > _lateNew ||
        _countUnread(slots) > _unread) {
      return false;
    }
    _best = audit;
    for (final MapEntry(:key, :value) in changes.entries) {
      current[key] = value;
    }
    _blocks.setAll(0, blocks);
    _prefix.replaceRange(from + 1, _prefix.length, prefix);
    return true;
  }

  int _sum(List<List<_Slot>> slots) => slots.fold(
    0,
    (sum, day) => sum + day.fold(0, (sum, slot) => sum + slot.minutes),
  );

  /// Tópicos abertos nos três últimos dias: a volta deles cai na semana
  /// seguinte, então a busca não acumula mais do que o guloso.
  int _countLateNew(List<List<_Slot>> slots) {
    final late = end.subtract(const Duration(days: 3));
    final known = {...first.keys};
    var count = 0;
    for (var i = 0; i < slots.length; i++) {
      for (final slot in slots[i]) {
        if (slot.whole || slot.recall) continue;
        if (known.add((slot.subject, slot.key)) &&
            !days[i].plan.date.isBefore(late)) {
          count++;
        }
      }
    }
    return count;
  }

  /// Matéria difícil ou nova começa o tópico pela teoria, quando há leitura.
  int _countUnread(List<List<_Slot>> slots) {
    final known = {...seen.keys};
    var count = 0;
    for (var i = 0; i < slots.length; i++) {
      for (final slot in slots[i]) {
        if (slot.whole || slot.recall) continue;
        if (known.add((slot.subject, slot.key)) &&
            _hard(slot.subject) &&
            slot.activity != StudyActivity.theory &&
            _canRead(slot.subject, days[i].plan.date)) {
          count++;
        }
      }
    }
    return count;
  }

  bool _hard(String subject) =>
      week.goal.levels[subject] == SubjectLevel.never ||
      week.goal.levels[subject] == SubjectLevel.hard;

  bool _canRead(String subject, DateTime date) =>
      (week.inventory[subject]?.topics[StudyActivity.theory]?.isNotEmpty ??
          false) &&
      (week._daysToExam(date) ?? 99) > 2;

  /// Na reta final, a matéria que decide a nota é só treino sem consulta.
  bool _closing(String subject, DateTime date) {
    final from = week._finalStart;
    return from != null && week._core(subject) && !date.isBefore(from);
  }

  /// Parte das durações mínimas e estica até a usual e depois até o teto.
  List<_Slot>? _fill(_SearchDay day, List<_Slot> slots) {
    final date = day.plan.date;
    final left = week._daysToExam(date);
    final late = left != null && left <= finalStretchDays;
    final available = day.plan.available;
    final room =
        min(available, max(day.budget, day.total)) -
        slots.fold(0, (sum, s) => sum + (s.fixed ? s.minutes : 0));
    bool brief(_Slot slot) => week._core(slot.subject) && available <= 240;
    final ranges = [
      for (final slot in slots)
        if (slot.fixed)
          (slot.minutes, slot.minutes, slot.minutes)
        else if (slot.recall)
          (
            minReviewBlock,
            late || day.budget >= 150 ? maxReviewBlock : minReviewBlock,
            maxReviewBlock,
          )
        else if (slot.activity == StudyActivity.theory)
          (
            minPracticeBlock,
            day.short
                ? minPracticeBlock
                : brief(slot)
                ? maxPracticeBlock
                : minDeepBlock,
            day.short
                ? maxPracticeBlock
                : brief(slot)
                ? coreTheoryBlock
                : maxDeepBlock,
          )
        else
          (minPracticeBlock, maxPracticeBlock, maxPracticeFor(available)),
    ];
    final minutes = [for (final (low, _, _) in ranges) low];
    var spare = room;
    for (var i = 0; i < slots.length; i++) {
      if (!slots[i].fixed) spare -= minutes[i];
    }
    if (spare < 0) return null;
    final used = <String, int>{};
    for (var i = 0; i < slots.length; i++) {
      used.update(
        slots[i].subject,
        (value) => value + minutes[i],
        ifAbsent: () => minutes[i],
      );
    }
    for (final step in [1, 2]) {
      var grew = true;
      while (grew && spare >= 5) {
        grew = false;
        for (var i = 0; i < slots.length; i++) {
          final limit = step == 1 ? ranges[i].$2 : ranges[i].$3;
          if (spare >= 5 &&
              minutes[i] + 5 <= limit &&
              (slots[i].whole ||
                  used[slots[i].subject]! + 5 <= maxSubjectPerDay)) {
            minutes[i] += 5;
            used[slots[i].subject] = used[slots[i].subject]! + 5;
            spare -= 5;
            grew = true;
          }
        }
      }
    }
    return [for (var i = 0; i < slots.length; i++) slots[i].sized(minutes[i])];
  }

  bool _valid(_SearchDay day, List<_Slot> slots) {
    final available = day.plan.available;
    final rules = dayRules(available);
    if (slots.length > rules.activities) return false;
    var mains = 0, total = 0;
    final topics = <(String, String)>{};
    final subjects = <String>{}, studied = <String>{};
    final used = <String, int>{};
    for (final slot in slots) {
      total += slot.minutes;
      if (!slot.recall) mains++;
      if (slot.whole) continue;
      if (!topics.add((slot.subject, slot.key))) return false;
      subjects.add(slot.subject);
      if (!slot.recall) studied.add(slot.subject);
      used.update(
        slot.subject,
        (value) => value + slot.minutes,
        ifAbsent: () => slot.minutes,
      );
    }
    // Nenhum dia esvazia para outro ficar melhor.
    if (total < min(day.total, day.budget) - 10) return false;
    if (total > available || used.values.any((m) => m > maxSubjectPerDay)) {
      return false;
    }
    final mainLimit = available <= 45 || day.short
        ? 1
        : max(1, (day.budget + 39) ~/ 40);
    if (mains > max(day.mains, mainLimit)) return false;
    // Dia curto continua de uma matéria; dia maior não perde a variedade.
    if (day.short && day.subjects.isNotEmpty) {
      if (!day.subjects.containsAll(subjects)) return false;
    }
    return subjects.length >= min(2, day.subjects.length) &&
        studied.length <= max(day.mainSubjects, rules.subjects);
  }

  // -------------------------------------------------------------- movimentos

  _Slot? _slot(
    _SearchDay day,
    String subject,
    _Topic topic,
    StudyActivity activity,
  ) {
    final source = week.inventory[subject];
    if (source == null) return null;
    final date = day.plan.date;
    final String? name;
    switch (activity) {
      case StudyActivity.theory:
        if (!_canRead(subject, date) || _closing(subject, date)) return null;
        name = topic.reading;
      case StudyActivity.questions:
        final practice = source.topics[StudyActivity.questions] ?? const [];
        if (!practice.any((value) => _key(value) == topic.key)) return null;
        name = topic.practice;
      case StudyActivity.flashcards:
        if (!week.strategy.spacedReview) return null;
        final cards = source.topics[StudyActivity.flashcards] ?? const [];
        final card = cards.indexWhere((value) => _key(value) == topic.key);
        if (card < 0) return null;
        name = cards[card];
      case StudyActivity.review:
        if (!week.strategy.spacedReview) return null;
        name = topic.reading ?? topic.practice;
      default:
        return null;
    }
    return _Slot((
      subject,
      activity,
      name,
      week._contentId(subject, activity, name),
    ));
  }

  static const _studies = [StudyActivity.theory, StudyActivity.questions];
  static const _recalls = [StudyActivity.review, StudyActivity.flashcards];

  List<_Move> _moves() {
    final inWeek = {
      for (final slots in current)
        for (final slot in slots)
          if (!slot.whole) (slot.subject, slot.key),
    };
    // Por matéria: os dois próximos tópicos inéditos e os dois já vistos há
    // mais tempo.
    final fresh = <String, List<_Topic>>{}, old = <String, List<_Topic>>{};
    for (final subject in week.goal.levels.keys) {
      final all = week._topicsOf(subject);
      fresh[subject] = all
          .where(
            (t) =>
                !seen.containsKey((subject, t.key)) &&
                !inWeek.contains((subject, t.key)),
          )
          .take(2)
          .toList();
      final known = [
        for (final topic in all)
          if (seen.containsKey((subject, topic.key)) ||
              inWeek.contains((subject, topic.key)))
            topic,
      ];
      final never = end;
      known.sort(
        (a, b) => (seen[(subject, a.key)] ?? never).compareTo(
          seen[(subject, b.key)] ?? never,
        ),
      );
      old[subject] = known;
    }

    final moves = <_Move>[];
    for (final d in open) {
      final day = days[d];
      final slots = current[d];
      List<_Slot> without(int i) => [...slots]..removeAt(i);
      void replace(int i, _Slot? next) {
        if (next == null || next.content == slots[i].content) return;
        moves.add(
          () => {
            d: [...slots]..[i] = next,
          },
        );
      }

      for (var i = 0; i < slots.length; i++) {
        final slot = slots[i];
        if (slot.fixed) continue;
        final subject = slot.subject;
        final same = week
            ._topicsOf(subject)
            .where((t) => t.key == slot.key)
            .firstOrNull;
        if (same != null) {
          for (final activity in [..._studies, ..._recalls]) {
            replace(i, _slot(day, subject, same, activity));
          }
        }
        for (final other in day.allowed) {
          for (final topic in fresh[other]!.take(other == subject ? 2 : 1)) {
            for (final activity in _studies) {
              replace(i, _slot(day, other, topic, activity));
            }
          }
          for (final topic in old[other]!.take(2)) {
            for (final activity in _recalls) {
              replace(i, _slot(day, other, topic, activity));
            }
          }
        }
        moves.add(() => {d: without(i)});
        for (final d2 in open) {
          if (d2 == d) continue;
          moves.add(
            () => {
              d: without(i),
              d2: [...current[d2], slot],
            },
          );
          if (d2 < d) continue;
          for (var j = 0; j < current[d2].length; j++) {
            final other = current[d2][j];
            if (other.fixed || other.content == slot.content) continue;
            moves.add(
              () => {
                d: [...slots]..[i] = other,
                d2: [...current[d2]]..[j] = slot,
              },
            );
          }
        }
      }
      void add(_Slot? next) {
        if (next == null) return;
        moves.add(
          () => {
            d: [...slots, next],
          },
        );
      }

      for (final subject in day.allowed) {
        for (final topic in old[subject]!.take(2)) {
          for (final activity in _recalls) {
            add(_slot(day, subject, topic, activity));
          }
        }
        for (final topic in fresh[subject]!.take(1)) {
          for (final activity in _studies) {
            add(_slot(day, subject, topic, activity));
          }
        }
      }
    }
    return moves;
  }

  // ----------------------------------------------------------------- escrita

  /// Devolve os dias ao calendário, na ordem de estudo e com o motivo de cada
  /// bloco conforme o que veio antes dele.
  void _write() {
    final known = {...first};
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      final date = day.plan.date;
      var slots = current[i];
      if (open.contains(i)) {
        final specials = slots.where((s) => s.whole).toList();
        final mains = slots.where((s) => !s.whole && !s.recall).toList();
        final recalls = slots.where((s) => s.recall).toList();
        // Intercalando ou em dia curto, a revisão entra depois do primeiro
        // bloco; sem intercalar, abre o dia.
        slots = [
          ...specials,
          if (week.strategy.interleave || week._isShort(day.budget)) ...[
            ...mains.take(1),
            ...recalls,
            ...mains.skip(1),
          ] else ...[
            ...recalls,
            ...mains,
          ],
        ];
        day.plan.replace([
          for (final slot in slots)
            (
              slot.content,
              slot.minutes,
              slot.fixed ? slot.reason : _reason(date, slot, known),
            ),
        ]);
      }
      for (final slot in slots) {
        if (slot.whole || slot.recall) continue;
        known.putIfAbsent((slot.subject, slot.key), () => date);
      }
    }
  }

  String _reason(
    DateTime date,
    _Slot slot,
    Map<(String, String), DateTime> known,
  ) {
    if (slot.recall) {
      return slot.activity == StudyActivity.flashcards
          ? flashcardReason
          : reviewReason;
    }
    final subject = slot.subject;
    final source = week.inventory[subject];
    final share = source?.examShare;
    final estimated = source?.shareEstimated ?? false;
    final left = week._daysToExam(date);
    if (left != null && left <= 2) return lastDaysReason;
    if (_closing(subject, date)) {
      return coreFinalReason(examShare: share, estimated: estimated);
    }
    if (slot.activity == StudyActivity.theory && _hard(subject)) {
      return theoryReason(examShare: share, estimated: estimated);
    }
    final since = known[(subject, slot.key)];
    if (slot.activity == StudyActivity.questions &&
        since != null &&
        since.isBefore(date)) {
      return retakeReason(
        days: date.difference(since).inDays,
        examShare: share,
        estimated: estimated,
      );
    }
    return subjectReason(
      level: week.goal.levels[subject]!,
      mastery: week.mastery[subject]!,
      attempted: source?.attempted ?? 0,
      correct: source?.correct ?? 0,
      examShare: share,
      estimated: estimated,
      eliminatory: source?.minimumCorrect != null,
      idleDays: null,
      daysToExam: left,
    );
  }
}
