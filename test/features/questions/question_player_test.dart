import 'package:efetivei/features/questions/domain/question_round.dart';
import 'package:efetivei/features/questions/ui/question_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Player {
  DateTime now = DateTime.utc(2026);
  final confirmed = <RoundAnswer>[];
  final delivered = <List<RoundAnswer>>[];
  bool failDelivery = false;

  Widget app(CorrectionMode mode, {bool timed = false, bool dark = false}) {
    var nextId = 0;
    return MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(2)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<RoundNext>(
                builder: (_) => QuestionPlayerScreen(
                  round: QuestionRound(
                    mode: mode,
                    newAttemptId: () => 'tentativa-${nextId++}',
                    deadline: timed
                        ? now.add(const Duration(seconds: 3))
                        : null,
                    questions: [
                      for (var i = 1; i <= 3; i++)
                        (
                          id: 'q$i',
                          subject: i.isOdd ? 'pt' : 'mat',
                          subjectLabel: i.isOdd ? 'Português' : 'Matemática',
                          topic: i.isOdd ? 'Crase' : 'Frações',
                          details: {
                            'prompt': 'Enunciado $i',
                            'options': {
                              'A': 'Alternativa A',
                              'B': 'Alternativa B',
                            },
                            'answer': 'B',
                            'explanation': 'Explicação $i',
                          },
                        ),
                    ],
                  ),
                  clock: () => now,
                  saveAnswer: (answer) async {
                    confirmed.add(answer);
                    return answer.choice == 'B';
                  },
                  submitAnswers: (answers) async {
                    delivered.add(answers);
                    if (failDelivery) return null;
                    return [for (final answer in answers) answer.choice == 'B'];
                  },
                ),
              ),
            ),
            child: const Text('Abrir treino'),
          ),
        ),
      ),
    );
  }
}

void _small(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 750);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _tap(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pula, marca, volta, troca, confirma e revê o gabarito', (
    tester,
  ) async {
    _small(tester);
    final player = _Player();
    await tester.pumpWidget(player.app(CorrectionMode.immediate, dark: true));
    await _tap(tester, 'Abrir treino');
    expect(
      tester.getSize(find.byTooltip('Mapa de questões')).height,
      greaterThanOrEqualTo(48),
    );
    await _tap(tester, 'Pular');
    expect(find.text('Enunciado 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Marcar para revisar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mapa de questões'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Questão 1, pulada'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Questão 2, marcada para revisar, atual'),
      findsOneWidget,
    );
    expect(find.text('Não vista · 1'), findsOneWidget);
    await _tap(tester, '1');
    await _tap(tester, 'Alternativa A');
    await _tap(tester, 'Alternativa B');
    expect(player.confirmed, isEmpty);
    await _tap(tester, 'Confirmar resposta');
    expect(player.confirmed.single.choice, 'B');
    expect(find.text('Explicação 1'), findsOneWidget);
    await _tap(tester, 'Próxima');
    await _tap(tester, 'Anterior');
    expect(find.text('Explicação 1'), findsOneWidget);
    expect(player.confirmed, hasLength(1));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.text('As respostas confirmadas ficam no histórico.'),
      findsOneWidget,
    );
    await _tap(tester, 'Sair da rodada');
    expect(find.text('Abrir treino'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'entrega com abertas, volta à primeira e repete envio com os mesmos IDs',
    (tester) async {
      _small(tester);
      final player = _Player()..failDelivery = true;
      await tester.pumpWidget(player.app(CorrectionMode.atEnd));
      await _tap(tester, 'Abrir treino');
      await _tap(tester, 'Pular');
      await _tap(tester, 'Alternativa A');
      await _tap(tester, 'Próxima');
      await _tap(tester, 'Próxima');
      expect(find.text('Faltam 2 questões'), findsOneWidget);
      await _tap(tester, 'Continuar respondendo');
      expect(find.text('Enunciado 1'), findsOneWidget);
      await _tap(tester, 'Próxima');
      await _tap(tester, 'Alternativa B');
      expect(find.text('Explicação 2'), findsNothing);
      await _tap(tester, 'Entregar rodada');
      await _tap(tester, 'Entregar mesmo assim');
      expect(player.confirmed, isEmpty);
      expect(player.delivered.single.single.questionId, 'q2');
      expect(player.delivered.single.single.choice, 'B');
      player.failDelivery = false;
      await _tap(tester, 'Tentar entregar de novo');
      expect(player.delivered.last, player.delivered.first);
      expect(find.text('1 de 3 acertos'), findsOneWidget);
      for (final text in [
        'Melhor desempenho · Matemática',
        'A melhorar · Português',
      ]) {
        final score = find.text(text);
        await tester.scrollUntilVisible(score, 100);
        expect(score, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'o tempo total esgotado fecha o mapa e entrega só a resposta escolhida',
    (tester) async {
      _small(tester);
      final player = _Player();
      await tester.pumpWidget(player.app(CorrectionMode.atEnd, timed: true));
      await _tap(tester, 'Abrir treino');
      await _tap(tester, 'Alternativa A');
      await tester.tap(find.byTooltip('Mapa de questões'));
      await tester.pumpAndSettle();
      player.now = player.now.add(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('O tempo acabou.'), findsOneWidget);
      expect(find.text('0 de 3 acertos'), findsOneWidget);
      expect(player.delivered.single.single.questionId, 'q1');
      await tester.scrollUntilVisible(find.text('Refazer as que errei'), 150);
      expect(find.text('Refazer as que errei'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
