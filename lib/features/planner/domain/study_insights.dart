import 'study_activity.dart';

typedef InsightScope = ({
  StudyActivity activity,
  String subjectKey,
  String? topic,
});

enum StudyMetric { questionAccuracy, mockExamAccuracy, flashcardRecall }

enum StudyShift { overnight, morning, afternoon, evening }

enum StudySuggestionAction {
  practiceQuestions,
  reviewMockExamErrors,
  revisitForgottenCards,
  maintainPractice,
  tryWeekday,
  tryShift,
}

final class StudyInsightThresholds {
  const StudyInsightThresholds({
    this.minimumDates = 3,
    this.minimumAttempts = 15,
    this.minimumDifferencePoints = 15,
    this.practiceAtOrBelowPercent = 70,
    this.maintainAtOrAbovePercent = 85,
  });

  final int minimumDates;
  final int minimumAttempts;
  final int minimumDifferencePoints;
  final int practiceAtOrBelowPercent;
  final int maintainAtOrAbovePercent;

  void _validate() {
    RangeError.checkValueInInterval(minimumDates, 2, 28, 'minimumDates');
    if (minimumAttempts < 1) {
      throw RangeError.range(minimumAttempts, 1, null, 'minimumAttempts');
    }
    RangeError.checkValueInInterval(
      minimumDifferencePoints,
      1,
      100,
      'minimumDifferencePoints',
    );
    RangeError.checkValueInInterval(
      practiceAtOrBelowPercent,
      0,
      99,
      'practiceAtOrBelowPercent',
    );
    RangeError.checkValueInInterval(
      maintainAtOrAbovePercent,
      practiceAtOrBelowPercent + 1,
      100,
      'maintainAtOrAbovePercent',
    );
  }
}

final class StudyPerformance {
  const StudyPerformance._(
    this.metric,
    this.activeDates,
    this.attempted,
    this.successful,
  );

  final StudyMetric metric;
  final int activeDates, attempted, successful;

  int get unsuccessful => attempted - successful;
  double get percent => successful * 100 / attempted;
}

typedef StudySummary = ({
  InsightScope scope,
  int sessionCount,
  int activeDates,
  int timedSessionCount,
  int? totalDurationSeconds,
  StudyPerformance? performance,
});

typedef StudyTimingGroup = ({int? weekday, StudyShift? shift});
typedef StudyTimingSample = ({
  StudyTimingGroup group,
  StudyPerformance performance,
});
typedef StudyTimingComparison = ({
  StudyTimingSample observed,
  StudyTimingSample suggested,
  double differencePoints,
});

typedef StudySuggestion = ({
  StudySuggestionAction action,
  StudySummary evidence,
  StudyTimingComparison? comparison,
});

typedef StudyInsights = ({
  List<StudySummary> summaries,
  List<StudySuggestion> suggestions,
});

/// Considera a data local de referência e as 27 datas anteriores.
/// Empates entre registros elegíveis do mesmo id usam os campos da sessão
/// como desempate estável depois do horário de início mais recente.
StudyInsights analyzeStudySessions(
  Iterable<StudySession> sessions, {
  required DateTime referenceLocal,
  StudyInsightThresholds thresholds = const StudyInsightThresholds(),
}) {
  if (referenceLocal.isUtc) {
    throw ArgumentError.value(referenceLocal, 'referenceLocal');
  }
  thresholds._validate();
  // Representar a data civil em UTC evita deslocamento no horário de verão.
  final firstDate = _civilDate(referenceLocal)
      .subtract(const Duration(days: 27));
  final byId = <String, StudySession>{};
  for (final session in sessions) {
    if (session.startedAt.isAfter(referenceLocal) ||
        _civilDate(session.startedAt).isBefore(firstDate)) {
      continue;
    }
    final previous = byId[session.id];
    if (previous == null || _compareSessions(session, previous) > 0) {
      byId[session.id] = session;
    }
  }

  final groups = <InsightScope, List<StudySession>>{};
  for (final session in byId.values) {
    (groups[_scopeOf(session)] ??= []).add(session);
  }
  final scopes = groups.keys.toList()..sort(_compareScopes);
  final summaries = <StudySummary>[];
  final suggestions = <StudySuggestion>[];
  for (final scope in scopes) {
    final metric = switch (scope.activity) {
      StudyActivity.questions => StudyMetric.questionAccuracy,
      StudyActivity.mockExam => StudyMetric.mockExamAccuracy,
      StudyActivity.flashcards => StudyMetric.flashcardRecall,
      _ => null,
    };
    final group = groups[scope]!;
    final dates = <DateTime>{};
    final score = _PerformanceTotals();
    final weekdays = <StudyTimingGroup, _PerformanceTotals>{};
    final shifts = <StudyTimingGroup, _PerformanceTotals>{};
    var timedSessions = 0;
    var duration = 0;
    for (final session in group) {
      final date = _civilDate(session.startedAt);
      dates.add(date);
      if (session.durationSeconds case final seconds?) {
        timedSessions++;
        duration += seconds;
      }
      if (metric == null || session.attempted == 0) continue;
      score.add(session, date);
      if (scope.topic == null) continue;
      final weekday = (weekday: date.weekday, shift: null);
      final shift = (
        weekday: null,
        shift: StudyShift.values[session.startedAt.hour ~/ 6],
      );
      (weekdays[weekday] ??= _PerformanceTotals()).add(session, date);
      (shifts[shift] ??= _PerformanceTotals()).add(session, date);
    }

    final performance = metric == null || score.attempted == 0
        ? null
        : score.snapshot(metric);
    final summary = (
      scope: scope,
      sessionCount: group.length,
      activeDates: dates.length,
      timedSessionCount: timedSessions,
      totalDurationSeconds: timedSessions == 0 ? null : duration,
      performance: performance,
    );
    summaries.add(summary);
    if (performance == null || !_hasSample(performance, thresholds)) continue;

    final action = _practiceAction(performance, thresholds);
    if (action != null) {
      suggestions.add((action: action, evidence: summary, comparison: null));
    }
    for (final (action, samples) in [
      (StudySuggestionAction.tryWeekday, weekdays),
      (StudySuggestionAction.tryShift, shifts),
    ]) {
      final comparison = _compareTiming(
        samples,
        performance.metric,
        thresholds,
      );
      if (comparison != null) {
        suggestions.add((
          action: action,
          evidence: summary,
          comparison: comparison,
        ));
      }
    }
  }

  return (
    summaries: List.unmodifiable(summaries),
    suggestions: List.unmodifiable(suggestions),
  );
}

DateTime _civilDate(DateTime time) =>
    DateTime.utc(time.year, time.month, time.day);

InsightScope _scopeOf(StudySession session) => (
  activity: session.activity,
  subjectKey: session.subjectKey,
  topic: session.topic,
);

int _compareScopes(InsightScope a, InsightScope b) {
  final activity = a.activity.index.compareTo(b.activity.index);
  if (activity != 0) return activity;
  final subject = a.subjectKey.compareTo(b.subjectKey);
  return subject == 0 ? (a.topic ?? '').compareTo(b.topic ?? '') : subject;
}

int _compareSessions(StudySession a, StudySession b) {
  final start = a.startedAt.compareTo(b.startedAt);
  if (start != 0) return start;
  final scope = _compareScopes(_scopeOf(a), _scopeOf(b));
  if (scope != 0) return scope;
  final attempts = a.attempted.compareTo(b.attempted);
  if (attempts != 0) return attempts;
  final successes = a.successful.compareTo(b.successful);
  if (successes != 0) return successes;
  return (a.durationSeconds ?? -1).compareTo(b.durationSeconds ?? -1);
}

final class _PerformanceTotals {
  final _dates = <DateTime>{};
  int attempted = 0;
  int successful = 0;

  void add(StudySession session, DateTime date) {
    _dates.add(date);
    attempted += session.attempted;
    successful += session.successful;
  }

  StudyPerformance snapshot(StudyMetric metric) =>
      StudyPerformance._(metric, _dates.length, attempted, successful);
}

bool _hasSample(StudyPerformance score, StudyInsightThresholds thresholds) =>
    score.activeDates >= thresholds.minimumDates &&
    score.attempted >= thresholds.minimumAttempts;

StudySuggestionAction? _practiceAction(
  StudyPerformance score,
  StudyInsightThresholds thresholds,
) {
  if (score.percent >= thresholds.maintainAtOrAbovePercent) {
    return StudySuggestionAction.maintainPractice;
  }
  if (score.percent > thresholds.practiceAtOrBelowPercent) return null;
  return switch (score.metric) {
    StudyMetric.questionAccuracy => StudySuggestionAction.practiceQuestions,
    StudyMetric.mockExamAccuracy => StudySuggestionAction.reviewMockExamErrors,
    StudyMetric.flashcardRecall => StudySuggestionAction.revisitForgottenCards,
  };
}

StudyTimingComparison? _compareTiming(
  Map<StudyTimingGroup, _PerformanceTotals> groups,
  StudyMetric metric,
  StudyInsightThresholds thresholds,
) {
  final eligible = <StudyTimingSample>[];
  for (final entry in groups.entries) {
    final performance = entry.value.snapshot(metric);
    if (_hasSample(performance, thresholds)) {
      eligible.add((group: entry.key, performance: performance));
    }
  }
  if (eligible.length < 2) return null;
  eligible.sort((a, b) {
    final rate = a.performance.percent.compareTo(b.performance.percent);
    if (rate != 0) return rate;
    final aOrder = a.group.weekday ?? a.group.shift!.index;
    final bOrder = b.group.weekday ?? b.group.shift!.index;
    return aOrder.compareTo(bOrder);
  });
  final observed = eligible.first;
  final suggested = eligible.last;
  final lower = observed.performance;
  final higher = suggested.performance;
  // Calcular a diferença antes da divisão preserva o limiar inclusive.
  final differencePoints =
      (higher.successful * lower.attempted -
          lower.successful * higher.attempted) *
      100 /
      (higher.attempted * lower.attempted);
  if (differencePoints < thresholds.minimumDifferencePoints) return null;
  return (
    observed: observed,
    suggested: suggested,
    differencePoints: differencePoints,
  );
}
