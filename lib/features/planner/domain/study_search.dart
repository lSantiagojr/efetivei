part of 'study_calendar.dart';

/// Busca local da checagem final: dá mais prioridade às matérias apontadas,
/// refaz a semana e só fica com ela se sobrarem menos falhas. É determinística.
const _searchRounds = 2;
const _searchBoost = 1.4;

typedef _Draft = ({_Planner planner, List<_DayPlan> plans, int cursor});

(_Draft, List<AuditGap>) _search(
  _Draft Function(Map<String, double> boost) build,
  List<AuditGap> Function(_Draft) check,
) {
  var best = build(const {});
  var gaps = check(best);
  var boost = <String, double>{};
  for (var round = 0; round < _searchRounds; round++) {
    final short = {for (final gap in gaps) ...gap.subjects};
    if (short.isEmpty) break;
    boost = {
      ...boost,
      for (final key in short) key: (boost[key] ?? 1) * _searchBoost,
    };
    final other = build(boost);
    final found = check(other);
    if (found.length >= gaps.length) break;
    (best, gaps) = (other, found);
  }
  return (best, gaps);
}
