/// O plano não é o mesmo para todo mundo: o prazo até a prova e o tempo por dia
/// escolhem o regime. Todos os parâmetros ficam nesta tabela.
library;

import 'study_profile.dart';

/// Regime pelo tamanho da preparação (da primeira semana até a prova).
enum StudyRegime { emergency, short, standard, long }

const emergencyDays = 10;
const shortDays = 42;
const standardDays = 120;

StudyRegime regimeFor(int? preparationDays) => switch (preparationDays) {
  null => StudyRegime.long,
  <= emergencyDays => StudyRegime.emergency,
  <= shortDays => StudyRegime.short,
  <= standardDays => StudyRegime.standard,
  _ => StudyRegime.long,
};

/// Percentuais por atividade: teoria, questões, correção e refação, revisão de
/// memória, redação e provas cronometradas. Somam 100.
typedef ActivityMix = ({
  int theory,
  int questions,
  int correction,
  int recall,
  int essay,
  int timed,
});

typedef RegimeRules = ({
  /// Alvo do regime.
  ActivityMix mix,

  /// Alvo na reta final.
  ActivityMix closing,

  /// Dias entre simulados completos; nulo quando o regime não faz completo.
  int? mockSpacing,

  /// Simulado completo só depois de tantos dias de preparação.
  int mockFrom,

  /// Dias entre redações no começo da preparação.
  int essaySpacing,
});

const regimeRules = <StudyRegime, RegimeRules>{
  StudyRegime.emergency: (
    mix: (
      theory: 8,
      questions: 45,
      correction: 10,
      recall: 22,
      essay: 7,
      timed: 8,
    ),
    closing: (
      theory: 8,
      questions: 45,
      correction: 10,
      recall: 22,
      essay: 7,
      timed: 8,
    ),
    mockSpacing: null,
    mockFrom: 0,
    essaySpacing: 7,
  ),
  StudyRegime.short: (
    mix: (
      theory: 22,
      questions: 31,
      correction: 15,
      recall: 10,
      essay: 10,
      timed: 12,
    ),
    closing: (
      theory: 14,
      questions: 36,
      correction: 15,
      recall: 15,
      essay: 10,
      timed: 10,
    ),
    mockSpacing: 14,
    mockFrom: 0,
    essaySpacing: 7,
  ),
  StudyRegime.standard: (
    mix: (
      theory: 23,
      questions: 36,
      correction: 11,
      recall: 12,
      essay: 10,
      timed: 8,
    ),
    closing: (
      theory: 10,
      questions: 40,
      correction: 15,
      recall: 16,
      essay: 9,
      timed: 10,
    ),
    mockSpacing: 14,
    // A partir do segundo mês.
    mockFrom: 28,
    essaySpacing: 7,
  ),
  StudyRegime.long: (
    mix: (
      theory: 28,
      questions: 37,
      correction: 8,
      recall: 13,
      essay: 8,
      timed: 6,
    ),
    closing: (
      theory: 10,
      questions: 40,
      correction: 15,
      recall: 16,
      essay: 9,
      timed: 10,
    ),
    mockSpacing: 28,
    mockFrom: 0,
    essaySpacing: 14,
  ),
};

/// Semanas iniciais em que o ciclo longo faz redação quinzenal.
const slowEssayDays = 56;

/// Mini-simulado do regime de emergência, a partir desta antecedência.
const miniMockMinDays = 5;
const minMiniMock = 60;
const maxMiniMock = 90;

/// Redação da emergência só com esta antecedência.
const emergencyEssayDays = 4;

/// Alvo da fase. O foco escolhido pelo aluno puxa para questões ou revisão.
ActivityMix targetMix(
  StudyRegime regime, {
  required bool closing,
  StudyFocus focus = StudyFocus.adaptive,
}) {
  final rules = regimeRules[regime]!;
  final mix = closing ? rules.closing : rules.mix;
  return switch (focus) {
    StudyFocus.adaptive => mix,
    StudyFocus.questions => (
      theory: mix.theory ~/ 2,
      questions: mix.questions + mix.theory - mix.theory ~/ 2,
      correction: mix.correction,
      recall: mix.recall,
      essay: mix.essay,
      timed: mix.timed,
    ),
    StudyFocus.finalReview => (
      theory: 0,
      questions: mix.questions,
      correction: mix.correction,
      recall: mix.recall + mix.theory,
      essay: mix.essay,
      timed: mix.timed,
    ),
  };
}

/// Regime pelo tempo do dia: quantas atividades cabem.
typedef DayRules = ({int activities, int subjects});

/// Até 45 min, uma atividade (e uma revisão curta); até 150, três; acima, cinco.
/// [subjects] é o máximo de matérias com estudo novo no dia.
DayRules dayRules(int available) => switch (available) {
  <= 45 => (activities: 2, subjects: 1),
  <= 150 => (activities: 3, subjects: 3),
  _ => (activities: 5, subjects: 5),
};
