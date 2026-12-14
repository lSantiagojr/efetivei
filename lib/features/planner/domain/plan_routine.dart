import 'study_profile.dart';

/// Disponibilidade recorrente e escolhas para a janela atual de sete dias.
/// A revisão exclusiva expira no fim da janela.
typedef PlanRoutine = ({
  StudyProfile profile,
  Map<int, List<String>> fixedWeekdays,
  bool reviewOnly,
});
