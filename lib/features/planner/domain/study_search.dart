part of 'study_calendar.dart';

/// Busca local da checagem final: dá mais prioridade às matérias apontadas,
/// compara a gravidade das falhas e mantém o plano anterior em empate.
const _searchRounds = 2;
const _searchBoost = 1.4;

typedef _Draft = ({_Planner planner, List<_DayPlan> plans, int cursor});

int _penalty(List<AuditGap> gaps) => gaps.fold(
  0,
  (sum, gap) =>
      sum +
      switch (gap.criterion) {
        AuditCriterion.corrections ||
        AuditCriterion.coherence ||
        AuditCriterion.newContent => 12,
        AuditCriterion.partContacts || AuditCriterion.topTopics => 8,
        AuditCriterion.priorityContacts || AuditCriterion.partShares => 5,
        AuditCriterion.timeUse => 1,
      },
);

(_Draft, List<AuditGap>) _search(
  _Draft Function(Map<String, double> boost) build,
  List<AuditGap> Function(_Draft, void Function(int)) check,
) {
  var best = build(const {});
  var hard = 0;
  var gaps = check(best, (n) => hard = n);
  var boost = <String, double>{};
  for (var round = 0; round < _searchRounds; round++) {
    final short = {for (final gap in gaps) ...gap.subjects};
    if (short.isEmpty) break;
    boost = {
      ...boost,
      for (final key in short) key: (boost[key] ?? 1) * _searchBoost,
    };
    final other = build(boost);
    var violations = 0;
    final found = check(other, (n) => violations = n);
    if (violations > hard ||
        (violations == hard && _penalty(found) >= _penalty(gaps))) {
      continue;
    }
    hard = violations;
    (best, gaps) = (other, found);
  }
  return (best, gaps);
}
