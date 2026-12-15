/// Regras puras do método de estudo: números e textos num só lugar. São
/// escolhas de produto para o piloto, não constantes científicas.
library;

import 'dart:math' show max, min;

import '../../goal/domain/goal.dart';
import 'study_regime.dart';
import 'subject_kind.dart';

const maxDailyStudy = 360;
const maxSubjectPerDay = 120;

// ------------------------------------------------------------ prioridade (R1)

/// Lacuna antes de haver respostas, pelo nível declarado.
const weakGap = 0.7, mediumGap = 0.5, strongGap = 0.25;

/// A partir desta lacuna a matéria é tratada como fraca; até [strongThreshold],
/// como forte.
const weakThreshold = 0.6, strongThreshold = 0.3;

/// O nível declarado vale como estas respostas na lacuna medida.
const gapPriorAnswers = 10;
const sharedTopicBoost = 1.3;

/// Limites da fatia de uma matéria no tempo de matéria.
const minSubjectShare = 0.03, maxSubjectShare = 0.5;
const strongShare = 0.05;
const dominantShare = 0.5, dominantFloor = 0.4;

/// A partir desta parte da nota, a matéria decide a prova.
const coreShare = 0.3;

/// Folga sobre o mínimo eliminatório antes de considerar a parte segura.
const minimumSlack = 0.1;
const defaultMinimumRatio = 0.5;

/// Contatos semanais com questões de uma parte com mínimo.
const partWeeklyContacts = 2;

/// Dias de estudo sem questões que uma parte com mínimo aguenta.
const idlePartDays = 14;

/// Quanto a fatia de uma matéria pode mudar de uma semana para a outra.
const maxWeeklyShift = 0.05;

// ------------------------------------------------- cobertura e retomada (R2-3)

/// Parte da incidência coberta antes de repetir.
const paretoShare = 0.75;

/// A primeira retomada vem 1 ou 2 dias depois.
const firstRetakeDays = 2;
const retakeFraction = 0.15;
const farExamDays = 42, nearRetakeCap = 7, farRetakeCap = 14;

/// Sem data de prova, os intervalos crescem nesta escada.
const openIntervals = [1, 3, 7, 14];

/// Dias até a próxima retomada de um tópico com [contacts] contatos.
int retakeInterval(int contacts, int? daysToExam) {
  if (contacts <= 1) return 1;
  if (daysToExam == null) {
    return openIntervals[min(contacts - 1, openIntervals.length - 1)];
  }
  final cap = daysToExam < farExamDays ? nearRetakeCap : farRetakeCap;
  return (daysToExam * retakeFraction).round().clamp(2, cap);
}

/// Minutos por tópico para o primeiro contato e as voltas dele.
const minutesPerTopic = 80;

// ----------------------------------------------------------------- durações

// Duração por tipo de atividade, em minutos múltiplos de 5.
const minReviewBlock = 10, maxReviewBlock = 15, maxNotebookBlock = 60;
const minPracticeBlock = 25, shortPracticeBlock = 20, usualPracticeBlock = 35;
const maxPracticeBlock = 50, maxDeepBlock = 60;
const minTheoryBlock = 20, usualTheoryBlock = 20, maxTheoryBlock = 45;
const maxLawTheoryBlock = 30;

/// Parte do bloco de questões reservada à correção.
const correctionShare = 0.3;

/// Teoria nas duas últimas semanas, no máximo esta parte do tempo.
const lateTheoryDays = 14;
const lateTheoryShare = 0.09;

/// Reta final: só questões, revisão ativa e caderno de erros.
const lastStretchDays = 5;

// --------------------------------------------------------- simulados (R7, R12)

/// Parte do tempo do simulado que vai para a correção.
const mockCorrectionShare = 0.4;
const maxDiagnosticBlock = 90, minDiagnosticBlock = 40;

/// Na emergência, diagnóstico e correção não passam desta parte do tempo.
const emergencyDiagnosticShare = 0.15;

/// Na emergência, temas novos da matéria mais pesada antes das retomadas.
const emergencyHeavyTopics = 5;
const miniMockMinutes = 40;
const retryBlock = 30;
const minCorrectionBlock = 20, maxCorrectionBlock = 60;

/// Dia que não comporta a prova inteira faz só a objetiva, até este tempo.
const objectiveMockMinutes = 180;

/// Intervalo entre simulados completos e antecedência do último.
const mockSpacingMin = 10, mockSpacingMax = 14, longMockSpacing = 28;
const lastMockMin = 7, lastMockMax = 10;

/// Simulado completo só com este prazo.
const fullMockPreparation = 14;

/// Primeiro dia útil do parcial da emergência, contado do começo.
const partialDayIndex = 3;

// ----------------------------------------------------------------- redação (R9)

const minEssayBlock = 45, maxEssayBlock = 60, smallEssayBlock = 40;
const gradingBlock = 25, minGradingBlock = 20, rewriteBlock = 20;
const rubricBlock = 30, maxRubricBlock = 45;
const essayRelevantShare = 0.1;

/// Uma a cada tantas redações pede a correção de outra pessoa.
const peerEvery = 3;

/// Redações mínimas com prazo de até [shortEssayDays] dias.
// Dois textos completos com correção e reescrita, até 20% do tempo útil.
const twoEssayBudget = 10 * (minEssayBlock + minGradingBlock + rewriteBlock);
const shortEssayDays = 7, shortEssayCount = 2;

// ------------------------------------------------------------- outros blocos

const strategyBlock = 20, minStrategyBlock = 15;
const wildcardBlock = 30;
const notebookBlock = 10;
const optionalBlock = 35;

const dailyCapMessage =
    'Mais de 6 h por dia rende pouco e cansa; montamos no máximo 6 h.';

/// Minutos do dia que viram estudo, até o teto diário.
int studyBudget(int available) => max(0, min(maxDailyStudy, available));

/// Máximo de blocos num dia.
int maxActivities(int available) => dayRules(available).activities;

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

/// Segura as fatias a [maxWeeklyShift] das da semana anterior, mantendo o total.
Map<String, double> limitShift(
  Map<String, double> target,
  Map<String, double> previous,
) {
  double low(String key) => max(0, (previous[key] ?? 0) - maxWeeklyShift);
  double high(String key) => (previous[key] ?? 0) + maxWeeklyShift;
  final shares = {
    for (final key in target.keys)
      key: target[key]!.clamp(low(key), high(key)).toDouble(),
  };
  for (var round = 0; round < target.length; round++) {
    final left = 1 - shares.values.fold(0.0, (a, b) => a + b);
    final open = [
      for (final key in shares.keys)
        if (left > 0 ? shares[key]! < high(key) : shares[key]! > low(key)) key,
    ];
    if (left.abs() < 1e-9 || open.isEmpty) break;
    for (final key in open) {
      shares[key] = (shares[key]! + left / open.length)
          .clamp(low(key), high(key))
          .toDouble();
    }
  }
  return shares;
}

// ------------------------------------------------------------------- motivos

const mockExamReason =
    'Simulado completo no horário e na duração da prova, com a redação';
const shortMockReason =
    'Simulado da prova objetiva no tempo real; a prova inteira não cabe no dia';
const diagnosticReason =
    'Diagnóstico: estime o desempenho por etapa e marque os chutes';
const mockReviewReason =
    'Corrigir o simulado: pontuar e separar erros e chutes';
const mockRetryReason =
    'Refazer sem olhar a solução os erros e chutes do simulado';
const partialReason = 'Parcial cronometrado: metade da prova, no ritmo do dia';
const partialWithEssayReason =
    'Parcial, 2ª parte: objetiva cronometrada logo após a redação; juntas são '
    'metade da prova';
const notebookReason =
    'Caderno de erros: refaça sem olhar os de ontem e os de 3 a 7 dias atrás';
const topicNotebookReason =
    'Caderno de erros: refaça sem consultar e explique a resposta.';

/// Dias entre as refações do mesmo tema no caderno de erros [P].
const notebookRedoGaps = [4, 8, 16];
const wildcardReason =
    'Reforço: definido pelo resultado do seu último simulado';
const strategyReason =
    'Estratégia de prova: divisão do tempo, ordem de resolução, chute e tempo '
    'para o gabarito';
const logisticsReason =
    'Checklist: documento, caneta, local, horário de saída e sono';
const rubricReason =
    'Estude a grade da banca e uma redação nota máxima; monte um esqueleto de '
    'introdução e conclusão';
const skeletonReason =
    'Feche o esqueleto de introdução e conclusão e reescreva de memória o seu '
    'pior parágrafo';
const essayReason =
    'Escreva no tempo real, à mão e no limite de linhas da prova';
const gradingReason =
    'Corrija a redação pela grade da banca e anote 2 erros para não repetir';
const rewriteReason =
    'Reescreva o pior parágrafo sem os 2 erros: é o que sobe a nota';
const peerHint = '; peça a outra pessoa que corrija também';

/// Marca um bloco fora da disponibilidade, que o aluno faz se quiser.
const optionalPrefix = '(opcional) ';

const emergencyMessage =
    'Faltam poucos dias: plano de reta final, focado no que mais rende.';

/// Saldo de viabilidade, em horas arredondadas para cima e para baixo.
String feasibilityMessage(int needed, int available) =>
    'Faltam ~${(needed / 60).ceil()} h de conteúdo; até a prova você tem '
    '~${available ~/ 60} h.';

const flashcardReason = 'Cartões: responda de cabeça antes de virar';
const lawCardsReason = 'Cartões dos artigos mais cobrados: responda de cabeça';
const formulaCardsReason = 'Cartões só das fórmulas: escreva antes de virar';
const reviewReason =
    'Recuperação: escreva de memória o que sabe do tema e confira depois';
const examEveReason = 'Véspera: só lembrar de cabeça, sem conteúdo novo';

const mixedReason = 'treino misturado: escolha o método antes de calcular';

/// Orientação de teoria pelo tipo de matéria. [authors] pede comparação.
String theoryReason(SubjectKind kind, {bool authors = false}) => switch (kind) {
  SubjectKind.procedure =>
    'Exemplo resolvido, depois um com partes faltando e então sozinho',
  SubjectKind.concept =>
    authors
        ? 'Teoria curta: pergunte por quê e monte a tabela autor × conceito'
        : 'Teoria curta: a cada ideia, pergunte por quê',
  SubjectKind.law =>
    'Lei seca: artigos mais cobrados, marcando prazos e exceções',
  SubjectKind.news =>
    'Retrospectiva dos últimos 12 meses: monte uma linha do tempo',
  SubjectKind.skill => 'Leia um texto e responda por escrito antes de conferir',
};

/// Orientação de prática pelo tipo de matéria.
String practiceHint(SubjectKind kind, {bool authors = false}) => switch (kind) {
  SubjectKind.procedure => 'resolva sozinho antes de ver a solução',
  SubjectKind.concept =>
    authors
        ? 'compare autor × conceito em cada alternativa'
        : 'justifique por que cada alternativa vale ou não',
  SubjectKind.law => 'questões da banca, conferindo o artigo na lei seca',
  SubjectKind.news => 'ligue cada questão ao fato e à data',
  SubjectKind.skill => 'prática com retorno: confira o raciocínio de cada item',
};

/// Primeiro contato pelas questões, com o retorno ao conteúdo dos erros.
String errorsHint(SubjectKind kind, {bool authors = false}) => switch (kind) {
  SubjectKind.procedure => 'comece resolvendo e reveja o método do que errar',
  SubjectKind.law => 'comece pelas questões e confira na lei o que errar',
  SubjectKind.news => 'comece pelas questões e pesquise o fato que errar',
  SubjectKind.concept when authors =>
    'comece pelas questões e ponha os erros na tabela autor × conceito',
  SubjectKind.concept ||
  SubjectKind.skill => 'comece pelas questões e leia a teoria só do que errar',
};

/// Questões e correção de um bloco, com o que mais importa sobre ele.
String questionsReason(int minutes, String detail, {String why = ''}) {
  final correction = (minutes * correctionShare).round();
  return '${minutes - correction} min de questões + $correction min de '
      'correção; $detail${why.isEmpty ? '' : '. $why'}';
}

/// Texto do peso na nota.
String shareText(double share) =>
    'cerca de ${max(1, (share * 100).round())}% da sua nota';
