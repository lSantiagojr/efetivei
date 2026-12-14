/// Regras puras do método de estudo. Os números são escolhas de produto para o
/// piloto, não constantes científicas.
library;

import 'dart:math' show max, min;

import '../../goal/domain/goal.dart';
import 'study_profile.dart';

const maxDailyStudy = 360;
const maxSubjectPerDay = 120;
const finalStretchDays = 28;

/// Matéria que sozinha vale metade da nota pode ocupar mais da semana.
const heavyShare = 0.5;
const heavyCap = 0.45;

// Duração por tipo de atividade, em minutos múltiplos de 5.
const minReviewBlock = 10;
const maxReviewBlock = 15;
const minPracticeBlock = 25;
const maxPracticeBlock = 35;
const minDeepBlock = 40;
const maxDeepBlock = 60;
const minEssayBlock = 50;
const maxEssayBlock = 60;
const rewriteBlock = 25;
const minCorrectionBlock = 20;
const maxCorrectionBlock = 45;
const maxExamEveStudy = 60;

/// Simulado completo no máximo a cada duas semanas.
const mockSpacingDays = 14;
const maxDiagnosticBlock = 120;

const dailyCapMessage =
    'Mais de 6 h por dia rende pouco e cansa; montamos no máximo 6 h.';

/// Minutos do dia que viram estudo: cerca de 15% ficam de folga, em passos de
/// 5 minutos, até o teto diário. A folga não encolhe um dia abaixo de um bloco.
int studyBudget(int available) {
  final withSlack = (available * 17 + 99) ~/ 100 * 5;
  return min(
    maxDailyStudy,
    min(available, max(min(available, minPracticeBlock), withSlack)),
  );
}

/// Máximo de atividades num dia: menos trocas em dias curtos.
int maxActivities(int available) => available <= 120 ? 3 : 5;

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
/// As matérias em [heavy] podem chegar a [heavyCap].
Map<String, double> cappedShares(
  Map<String, double> priorities, {
  Set<String> heavy = const {},
}) {
  final cap = weeklyCap(priorities.length);
  double capOf(String key) => heavy.contains(key) ? max(cap, heavyCap) : cap;
  final shares = <String, double>{};
  final open = {...priorities};
  var left = 1.0;
  while (open.isNotEmpty) {
    final total = open.values.fold(0.0, (a, b) => a + b);
    final over = [
      for (final entry in open.entries)
        if (left * entry.value / total > capOf(entry.key)) entry.key,
    ];
    if (over.isEmpty) {
      for (final entry in open.entries) {
        shares[entry.key] = left * entry.value / total;
      }
      break;
    }
    for (final key in over) {
      shares[key] = capOf(key);
      left -= capOf(key);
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

const mockExamReason = 'Simulado: mede seu ritmo na prova inteira';
const diagnosticReason = 'Diagnóstico: mostra de onde você parte';
const mockReviewReason = 'Corrigir o simulado: cada erro vira o próximo alvo';
const essayReason = 'Redação: treinar antes evita travar na prova';
const rewriteReason = 'Reescrever a redação: corrigir é o que sobe a nota';
const reviewReason = 'Revisão: rever agora evita esquecer';
const flashcardReason = 'Cartões: lembrar de cabeça fixa o conteúdo';
const examEveReason = 'Véspera da prova: só uma revisão leve';

/// Texto do peso na nota; "estimado" quando o edital não separa por matéria.
String shareText(double share, {required bool estimated}) =>
    'cerca de ${max(1, (share * 100).round())}% da sua nota'
    '${estimated ? ' (estimado)' : ''}';

/// Por que esta matéria entrou no dia, com dado do aluno quando houver.
/// [idleDays] vem preenchido quando a matéria entrou por estar parada.
String subjectReason({
  required SubjectLevel level,
  required double mastery,
  required int attempted,
  required int correct,
  required double? examShare,
  bool estimated = false,
  required bool eliminatory,
  required int? idleDays,
  required int? daysToExam,
}) {
  if (daysToExam != null && daysToExam <= 2) {
    return 'Prova chegando: treine o que você já viu';
  }
  if (idleDays != null) {
    return 'Faz $idleDays dias que esta matéria não aparece';
  }
  final accuracy = attempted >= 10 ? (correct * 100 / attempted).round() : null;
  if (examShare != null) {
    final stage = mastery < 0.45
        ? 'você ainda está começando'
        : accuracy != null
        ? 'você acerta $accuracy% aqui'
        : mastery < 0.65
        ? 'ainda dá para ganhar pontos'
        : 'vale manter o que você sabe';
    return 'Vale ${shareText(examShare, estimated: estimated)} e $stage';
  }
  if (eliminatory) return 'Tem mínimo de acertos: não pode ficar de fora';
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
