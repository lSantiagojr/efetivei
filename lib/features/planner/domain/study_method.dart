/// Regras puras do método de estudo. Os números são escolhas de produto para o
/// piloto, não constantes científicas.
library;

import 'dart:math' show max, min;

import '../../goal/domain/goal.dart';
import 'study_profile.dart';

const maxDailyStudy = 360;
const minSubjectBlock = 25;
const minReviewBlock = 10;
const maxReviewBlock = 25;
const maxBlock = 90;
const maxSubjectPerDay = 120;
const finalStretchDays = 28;

const dailyCapMessage =
    'Mais de 6 h por dia rende pouco e cansa; montamos no máximo 6 h.';

/// Minutos do dia que viram estudo: cerca de 15% ficam de folga, em passos de
/// 5 minutos, até o teto diário. A folga não encolhe um dia abaixo de um bloco.
int studyBudget(int available) {
  final withSlack = (available * 17 + 99) ~/ 100 * 5;
  return min(
    maxDailyStudy,
    min(available, max(min(available, minSubjectBlock), withSlack)),
  );
}

/// Quantas matérias cabem num dia. [minutes] é o tempo para matérias, sem
/// revisões, e decide a posição dentro das faixas maiores.
int subjectsPerDay(int available, int minutes) {
  final day = min(available, maxDailyStudy);
  final byTime = (minutes / 60).round();
  if (day <= 40) return 1;
  if (day <= 100) return 2;
  if (day <= 240) return byTime.clamp(3, 4);
  return byTime.clamp(4, 6);
}

/// Domínio estimado: os acertos pesam mais conforme as respostas acumulam.
/// O nível declarado vale como 20 respostas de partida.
double subjectMastery(SubjectLevel level, int attempted, int correct) {
  final start = switch (level) {
    SubjectLevel.never => 0.35,
    SubjectLevel.hard => 0.45,
    SubjectLevel.medium => 0.55,
    SubjectLevel.easy => 0.75,
  };
  return (correct + 20 * start) / (attempted + 20);
}

double subjectPriority(double weight, double mastery) =>
    weight * max(0.85 - mastery, 0.05);

/// Teto de uma matéria na semana. Com menos de quatro matérias, 30% deixaria
/// tempo sem dono, então o teto sobe.
double weeklyCap(int subjects) =>
    subjects == 0 ? 1 : min(1, max(0.30, 1.2 / subjects));

/// Fatias proporcionais à prioridade; o que passa do teto vai para as demais.
Map<String, double> cappedShares(Map<String, double> priorities) {
  final cap = weeklyCap(priorities.length);
  final shares = <String, double>{};
  final open = {...priorities};
  var left = 1.0;
  while (open.isNotEmpty) {
    final total = open.values.fold(0.0, (a, b) => a + b);
    final over = [
      for (final entry in open.entries)
        if (left * entry.value / total > cap) entry.key,
    ];
    if (over.isEmpty) {
      for (final entry in open.entries) {
        shares[entry.key] = left * entry.value / total;
      }
      break;
    }
    for (final key in over) {
      shares[key] = cap;
      left -= cap;
      open.remove(key);
    }
  }
  return shares;
}

/// Máximo de dias que uma matéria fica sem aparecer.
int maxIdleDays(int? daysToExam) =>
    daysToExam == null ? 7 : (daysToExam * 0.15).round().clamp(2, 14);

/// Proporção da semana, em percentuais.
typedef ActivityMix = ({int theory, int questions, int review});

ActivityMix activityMix({
  required StudyFocus focus,
  required int? daysToExam,
  required double mastery,
}) {
  if (focus == StudyFocus.finalReview) {
    return (theory: 0, questions: 65, review: 35);
  }
  if (daysToExam != null && daysToExam <= finalStretchDays) {
    return (theory: 10, questions: 60, review: 30);
  }
  if (focus == StudyFocus.questions) {
    return (theory: 10, questions: 70, review: 20);
  }
  if ((daysToExam != null && daysToExam <= 42) || mastery >= 0.5) {
    return (theory: 30, questions: 50, review: 20);
  }
  return (theory: 50, questions: 35, review: 15);
}

/// Reparte [minutes] entre matérias: cada uma começa no bloco mínimo e recebe
/// passos de 5 minutos conforme a prioridade, sem passar do próprio teto.
Map<String, int> splitMinutes(
  int minutes,
  Map<String, double> priorities,
  Map<String, int> caps,
) {
  final result = {for (final key in priorities.keys) key: minSubjectBlock};
  var left = minutes - minSubjectBlock * result.length;
  while (left > 0) {
    String? next;
    var best = 0.0;
    for (final entry in result.entries) {
      if (entry.value >= caps[entry.key]!) continue;
      final claim = priorities[entry.key]! / entry.value;
      if (next == null || claim > best) {
        next = entry.key;
        best = claim;
      }
    }
    if (next == null) break;
    final step = min(min(5, left), caps[next]! - result[next]!);
    result[next] = result[next]! + step;
    left -= step;
  }
  return result;
}

const mockExamReason = 'Simulado: mede seu ritmo';
const essayReason = 'Redação: treinar antes evita travar na prova';
const reviewReason = 'Revisão: rever agora evita esquecer';
const flashcardReason = 'Cartões: lembrar de cabeça fixa o conteúdo';

/// Por que esta matéria entrou no dia, com dado do aluno quando houver.
/// [idleDays] é nulo quando a matéria ainda não apareceu em nenhum plano.
String subjectReason({
  required SubjectLevel level,
  required double mastery,
  required int attempted,
  required int correct,
  required double? examShare,
  required bool eliminatory,
  required int? idleDays,
  required int? daysToExam,
}) {
  if (daysToExam != null && daysToExam <= 2) {
    return 'Véspera da prova: treine o que você já viu';
  }
  if (idleDays != null && idleDays >= maxIdleDays(daysToExam)) {
    return 'Faz $idleDays dias que esta matéria não aparece';
  }
  if (eliminatory) return 'Tem mínimo de acertos: não pode ficar de fora';
  final accuracy = attempted >= 10 ? (correct * 100 / attempted).round() : null;
  if (examShare != null) {
    final share = max(1, (examShare * 100).round());
    final stage = mastery < 0.45
        ? 'você ainda está começando'
        : accuracy != null
        ? 'você acerta $accuracy% aqui'
        : mastery < 0.65
        ? 'ainda dá para ganhar pontos'
        : 'vale manter o que você sabe';
    return 'Vale $share% da prova e $stage';
  }
  if (daysToExam != null && daysToExam <= finalStretchDays) {
    return 'Reta final: praticar rende mais agora';
  }
  if (accuracy != null) {
    return mastery < 0.65
        ? 'Você acerta $accuracy% aqui: dá para subir'
        : 'Você acerta $accuracy% aqui: vale manter';
  }
  return switch (level) {
    SubjectLevel.never => 'Você ainda está começando nesta matéria',
    SubjectLevel.hard => 'Matéria difícil para você: contato frequente ajuda',
    SubjectLevel.medium => 'Praticar agora ajuda a subir seu nível',
    SubjectLevel.easy => 'Você vai bem aqui: um contato mantém o nível',
  };
}
