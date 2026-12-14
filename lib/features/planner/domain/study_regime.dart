/// O plano depende do prazo até a prova e do tempo de cada dia. Calendário:
/// feriados e limites por dia.
library;

import 'dart:math' show min;

import 'study_method.dart';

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

/// Feriados nacionais de data fixa (mês, dia).
const nationalHolidays = {
  (1, 1),
  (4, 21),
  (5, 1),
  (9, 7),
  (10, 12),
  (11, 2),
  (11, 15),
  (11, 20),
  (12, 25),
};

bool isHoliday(DateTime date) =>
    nationalHolidays.contains((date.month, date.day));

/// Parte da capacidade usada num feriado.
const holidayShare = 0.5;

/// A véspera usa de 40% a 60% do dia, com teto.
const eveShare = 0.5;
const maxEveStudy = 150;

/// Minutos que viram estudo numa data. [available] já desconta pausas e a
/// prova; [daysToExam] nulo é plano sem data.
int dayCapacity(DateTime date, int available, int? daysToExam) {
  var capacity = studyBudget(available);
  if (isHoliday(date)) {
    capacity = min(capacity, (available * holidayShare).floor());
  }
  if (daysToExam == 1) {
    capacity = min(min(capacity, maxEveStudy), (available * eveShare).floor());
  }
  return capacity ~/ 5 * 5;
}

/// Dias finais sem conteúdo novo: a última semana ou, em prazo curto, os
/// últimos 20%.
int noNewDays(int preparationDays) => (preparationDays ~/ 5).clamp(1, 7);

/// Regime pelo tempo do dia: blocos e matérias que cabem.
typedef DayRules = ({int activities, int subjects});

DayRules dayRules(int available) => switch (available) {
  <= 45 => (activities: 2, subjects: 2),
  <= 90 => (activities: 4, subjects: 2),
  <= 150 => (activities: 6, subjects: 3),
  <= 300 => (activities: 9, subjects: 5),
  _ => (activities: 12, subjects: 7),
};
