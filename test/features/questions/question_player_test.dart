import 'package:efetivei/features/questions/domain/question_round.dart';
import 'package:efetivei/features/questions/ui/question_map.dart';
import 'package:efetivei/features/questions/ui/question_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:efetivei/features/questions/ui/widgets/desktop_question_layout.dart';
import 'package:material_ui/material_ui.dart';

class _Player {
  DateTime now = DateTime.utc(2026);
  final confirmed = <RoundAnswer>[];
  final delivered = <List<RoundAnswer>>[];
  bool failDelivery = false;
  bool throwConfirm = false;
  bool throwDelivery = false;
  bool throwFavorite = false;
  bool favoritesEnabled = false;
  String? prompt;
  bool reduced = false;
  bool singleSubject = false;
  int count = 3;
  bool variedSubjects = false;

  Widget app(CorrectionMode mode, {bool timed = false, bool dark = false}) {
    var nextId = 0;
    return MaterialApp(
      theme: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        appBarTheme: const AppBarTheme(
          titleTextStyle: TextStyle(
            fontSize: 20,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(2),
          disableAnimations: reduced,
        ),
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
                      for (var i = 1; i <= count; i++)
                        (
                          id: 'q$i',
                          subject: variedSubjects
                              ? 's${i % 10}'
                              : singleSubject || i.isOdd
                              ? 'pt'
                              : 'mat',
                          subjectLabel: variedSubjects
                              ? 'Matéria ${i % 10}'
                              : singleSubject || i.isOdd
                              ? 'Português'
                              : 'Matemática',
                          topic: i.isOdd ? 'Crase' : 'Frações',
                          details: {
                            'prompt': prompt ?? 'Enunciado $i',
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
                    if (throwConfirm) throw StateError('save');
                    confirmed.add(answer);
                    return answer.choice == 'B';
                  },
                  isFavorite: favoritesEnabled ? (_) => false : null,
                  setFavorite: (_, _) async {
                    if (throwFavorite) throw StateError('favorite');
                    return true;
                  },
                  submitAnswers: (answers) async {
                    delivered.add(answers);
                    if (throwDelivery) throw StateError('submit');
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
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _rebuildClosingRoute(
  WidgetTester tester,
  ModalRoute<dynamic> route,
) async {
  await tester.pump();
  expect(route.animation!.status, AnimationStatus.reverse);
  // Reproduz uma invalidação da página enquanto a rota ainda está na tela.
  // ignore: invalid_use_of_protected_member
  route.changedExternalState();
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('player composition at $width', (tester) async {
      tester.view.physicalSize = Size(width, width >= 960 ? 768 : 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = _Player();
      await tester.pumpWidget(player.app(CorrectionMode.immediate));
      await _tap(tester, 'Abrir treino');
      expect(
        find.byType(DesktopQuestionLayout),
        width < 960 ? findsNothing : findsOneWidget,
      );
      if (width >= 960) {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(player.confirmed.single.choice, 'B');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(find.text('Enunciado 2'), findsOneWidget);
        await tester.tap(find.byType(DropdownButton<QuestionMapState>));
        await tester.pumpAndSettle();
        await _tap(tester, 'Respondida (1)');
        expect(find.text('2'), findsNothing);
        await tester.tap(find.byType(DropdownButton<QuestionMapState>));
        await tester.pumpAndSettle();
        await _tap(tester, 'Mostrar todas (3)');
      }
    });
  }

  for (final width in [1024.0, 1366.0, 1920.0]) {
    for (final count in [5, 20, 60, 120]) {
      testWidgets('desktop player with $count items at $width', (tester) async {
        tester.view.physicalSize = Size(width, 768);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final player = _Player()
          ..count = count
          ..variedSubjects = count != 20
          ..singleSubject = count == 20;
        await tester.pumpWidget(
          player.app(CorrectionMode.immediate, dark: count >= 60),
        );
        await _tap(tester, 'Abrir treino');
        expect(find.byType(DesktopQuestionLayout), findsOneWidget);
        expect(find.text('1').hitTestable(), findsOneWidget);
        expect(find.text('2').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'desktop deferred correction delivers pending and confirmed choices',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = _Player();
      await tester.pumpWidget(player.app(CorrectionMode.atEnd));
      await _tap(tester, 'Abrir treino');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pumpAndSettle();
      expect(find.text('Escolhida, falta confirmar'), findsOneWidget);
      expect(find.text('Pular'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await _tap(tester, 'Entregar rodada');
      await _tap(tester, 'Entregar mesmo assim');
      expect(player.delivered.single.map((answer) => answer.questionId), [
        'q1',
        'q2',
      ]);
      expect(player.delivered.single.map((answer) => answer.choice), [
        'A',
        'B',
      ]);
    },
  );

  testWidgets('desktop deferred timeout delivers the latest pending choices', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    await tester.pumpWidget(player.app(CorrectionMode.atEnd, timed: true));
    await _tap(tester, 'Abrir treino');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    player.now = player.now.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(player.delivered.single.map((answer) => answer.choice), ['B', 'A']);
    expect(find.text('O tempo acabou.'), findsOneWidget);
  });

  testWidgets('desktop deferred choices survive resize and filter focus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    await tester.pumpWidget(player.app(CorrectionMode.atEnd));
    await _tap(tester, 'Abrir treino');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<QuestionMapState>));
    await tester.pumpAndSettle();
    await _tap(tester, 'A confirmar (1)');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Enunciado 1'), findsOneWidget);
    tester.view.physicalSize = const Size(400, 850);
    await tester.pumpAndSettle();
    expect(find.text('Escolhida, falta confirmar'), findsNothing);
    tester.view.physicalSize = const Size(1366, 768);
    await tester.pumpAndSettle();
    expect(find.text('Confirmar resposta'), findsNothing);
    await _tap(tester, 'Entregar rodada');
    await _tap(tester, 'Entregar mesmo assim');
    expect(player.delivered.single.single.choice, 'A');
  });

  for (final width in [1024.0, 1366.0, 1920.0]) {
    testWidgets('desktop actions follow the entire card at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = _Player()
        ..prompt = List.filled(24, 'Enunciado comprido.').join('\n');
      await tester.pumpWidget(player.app(CorrectionMode.immediate));
      await _tap(tester, 'Abrir treino');
      final footer = find.text('Confirmar resposta');
      final reading = find.ancestor(
        of: footer,
        matching: find.byType(SingleChildScrollView),
      );
      expect(reading, findsOneWidget);
      expect(
        find.descendant(of: reading, matching: find.text('Alternativa B')),
        findsOneWidget,
      );
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).last).bottomNavigationBar,
        isNull,
      );
      expect(
        tester.getBottomLeft(find.text('Alternativa B')).dy,
        lessThan(tester.getTopLeft(footer).dy),
      );
      await tester.ensureVisible(footer);
      await tester.pumpAndSettle();
      expect(footer.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop correction includes blank questions after delivery', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    await tester.pumpWidget(player.app(CorrectionMode.atEnd));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Entregar rodada');
    await _tap(tester, 'Entregar mesmo assim');
    await _tap(tester, 'Rever correção');
    expect(find.text('Em branco'), findsWidgets);
    expect(find.textContaining('Gabarito'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Enunciado 2'), findsOneWidget);
  });
  testWidgets('BUG-017: save exception unlocks confirmation', (tester) async {
    final player = _Player()..throwConfirm = true;
    await tester.pumpWidget(player.app(CorrectionMode.immediate));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Alternativa B');
    await _tap(tester, 'Confirmar resposta');
    expect(
      find.text('A resposta não foi salva. Tente novamente.'),
      findsOneWidget,
    );
    expect(find.text('Confirmar resposta'), findsOneWidget);
    player.throwConfirm = false;
    await _tap(tester, 'Confirmar resposta');
    expect(player.confirmed.single.choice, 'B');
    expect(tester.takeException(), isNull);
  });

  testWidgets('BUG-018: submit exception allows retry and exit', (
    tester,
  ) async {
    final player = _Player()..throwDelivery = true;
    await tester.pumpWidget(player.app(CorrectionMode.atEnd));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Alternativa B');
    await _tap(tester, 'Entregar rodada');
    await _tap(tester, 'Entregar mesmo assim');
    expect(find.text('Tentar entregar de novo'), findsOneWidget);
    await _tap(tester, 'Tentar entregar de novo');
    expect(player.delivered.last, player.delivered.first);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _tap(tester, 'Sair da rodada');
    expect(find.text('Abrir treino'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BUG-021: favorite exception unlocks star', (tester) async {
    final player = _Player()
      ..favoritesEnabled = true
      ..throwFavorite = true;
    await tester.pumpWidget(player.app(CorrectionMode.immediate));
    await _tap(tester, 'Abrir treino');
    await tester.tap(find.byTooltip('Favoritar questão'));
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível salvar a favorita.'), findsOneWidget);
    player.throwFavorite = false;
    await tester.tap(find.byTooltip('Favoritar questão'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remover favorita'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('rodapé e título a 320 dp com texto 2x, escuro=$dark', (
      tester,
    ) async {
      _small(tester);
      final player = _Player()..reduced = true;
      await tester.pumpWidget(player.app(CorrectionMode.immediate, dark: dark));
      await _tap(tester, 'Abrir treino');
      final title = find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            (widget.data == 'Questão 1 de 3' ||
                widget.semanticsLabel == 'Questão 1 de 3'),
      );
      final paragraph = find.descendant(
        of: title,
        matching: find.byType(RichText),
      );
      expect(
        tester.renderObject<RenderParagraph>(paragraph).text.style?.decoration,
        TextDecoration.none,
      );
      expect(tester.widget<Text>(title).style?.decoration, TextDecoration.none);
      final confirm = find.text('Confirmar resposta');
      expect(confirm.hitTestable(), findsOneWidget);
      expect(
        find.descendant(
          of: find.byWidget(
            tester.widget<Scaffold>(find.byType(Scaffold)).bottomNavigationBar!,
          ),
          matching: confirm,
        ),
        findsOneWidget,
      );
      await _tap(tester, 'Alternativa B');
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(player.confirmed.single.choice, 'B');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('exibe enunciado sem a quebra no meio da frase', (tester) async {
    final original = 'Uma de 30\nmil.\n\nConsidere:\n1. Primeiro\n2. Segundo';
    final player = _Player()..prompt = original;
    await tester.pumpWidget(player.app(CorrectionMode.immediate));
    await _tap(tester, 'Abrir treino');
    expect(
      find.text(original.replaceFirst('30\nmil', '30 mil')),
      findsOneWidget,
    );
    expect(find.text(original), findsNothing);
  });

  testWidgets('mapa distingue escolha, revisão e confirmação', (tester) async {
    _small(tester);
    final player = _Player()..reduced = true;
    await tester.pumpWidget(player.app(CorrectionMode.immediate));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Alternativa B');
    expect(find.text('Pular'), findsOneWidget);
    expect(find.text('Escolhida, falta confirmar'), findsOneWidget);
    await tester.tap(find.byTooltip('Marcar para revisar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mapa de questões'));
    await tester.pump();
    expect(find.text('Respondida · 0'), findsOneWidget);
    expect(find.text('Escolhida, falta confirmar · 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('1').hitTestable(),
      100,
      scrollable: find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(
      find.bySemanticsLabel(
        'Questão 1, marcada para revisar, escolhida, falta confirmar, atual',
      ),
      findsOneWidget,
    );
    await _tap(tester, '1');
    await _tap(tester, 'Pular');
    expect(find.text('Enunciado 2'), findsOneWidget);
    await _tap(tester, 'Anterior');
    await _tap(tester, 'Confirmar resposta');
    await tester.tap(find.byTooltip('Mapa de questões'));
    await tester.pumpAndSettle();
    expect(find.text('Respondida · 1'), findsOneWidget);
    expect(find.text('Marcada para revisar · 1'), findsOneWidget);
    expect(find.text('Escolhida, falta confirmar · 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final close in ['sistema', 'fora do mapa', 'escolher questão']) {
    testWidgets('volta do treino após fechar o mapa por $close', (
      tester,
    ) async {
      _small(tester);
      final player = _Player();
      await tester.pumpWidget(player.app(CorrectionMode.immediate));
      await _tap(tester, 'Abrir treino');
      await _tap(tester, 'Alternativa B');
      await _tap(tester, 'Confirmar resposta');
      await tester.tap(find.byTooltip('Mapa de questões'));
      await tester.pumpAndSettle();
      final map = ModalRoute.of(tester.element(find.byType(QuestionMap)))!;
      switch (close) {
        case 'sistema':
          await tester.binding.handlePopRoute();
        case 'fora do mapa':
          await tester.tapAt(const Offset(10, 20));
        default:
          await tester.tap(find.text('2'));
      }
      await _rebuildClosingRoute(tester, map);
      expect(find.text('Questões'), findsNothing);
      if (close == 'escolher questão') {
        expect(find.text('Enunciado 2'), findsOneWidget);
        await _tap(tester, 'Alternativa A');
      }
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      final dialog = ModalRoute.of(tester.element(find.byType(AlertDialog)))!;
      await tester.tap(find.text('Continuar rodada'));
      await _rebuildClosingRoute(tester, dialog);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Sair do treino?'), findsOneWidget);
      await _tap(tester, 'Sair da rodada');
      expect(find.text('Abrir treino'), findsOneWidget);
      expect(player.confirmed.single.questionId, 'q1');
      expect(player.delivered, isEmpty);
    });
  }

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
        'Mandou bem em Matemática! Bora revisar Português?',
        'Português · 0 de 2',
        'Matemática · 1 de 1',
      ]) {
        final score = find.text(text);
        await tester.scrollUntilVisible(score, 100);
        expect(score, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('uma matéria com acerto parcial tem um único destaque', (
    tester,
  ) async {
    final player = _Player()..singleSubject = true;
    await tester.pumpWidget(player.app(CorrectionMode.atEnd));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Alternativa B');
    await _tap(tester, 'Entregar rodada');
    await _tap(tester, 'Entregar mesmo assim');
    await tester.scrollUntilVisible(find.text('Bora revisar Português?'), 100);
    expect(find.text('Bora revisar Português?'), findsOneWidget);
    expect(find.textContaining('Mandou bem em Português'), findsNothing);
    await tester.scrollUntilVisible(find.text('Trocar conteúdo'), 100);
  });

  testWidgets('o relógio continua após falha até o prazo expirar', (
    tester,
  ) async {
    final player = _Player()..failDelivery = true;
    await tester.pumpWidget(player.app(CorrectionMode.atEnd, timed: true));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Alternativa B');
    await _tap(tester, 'Entregar rodada');
    await _tap(tester, 'Entregar mesmo assim');
    player.now = player.now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.textContaining('Tempo restante'));
    expect(find.text('Tempo restante · 00:02'), findsOneWidget);
    player.now = player.now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Tempo restante · 00:00'), findsOneWidget);
    expect(player.delivered, hasLength(1));
    player.failDelivery = false;
    await _tap(tester, 'Tentar entregar de novo');
    expect(find.text('O tempo acabou.'), findsOneWidget);
    expect(player.delivered.last, player.delivered.first);
  });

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
  testWidgets('resposta errada aparece no mapa como errada, com ícone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    await tester.pumpWidget(player.app(CorrectionMode.immediate));
    await _tap(tester, 'Abrir treino');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Questão 1, errada')), findsOneWidget);
    expect(find.byIcon(Icons.close), findsWidgets);
    // O filtro "Respondida" conta certas e erradas.
    await tester.tap(find.byType(DropdownButton<QuestionMapState>));
    await tester.pumpAndSettle();
    expect(find.text('Respondida (1)'), findsOneWidget);
  });

  testWidgets('diálogo de entrega no celular alinha o texto à esquerda', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    await tester.pumpWidget(player.app(CorrectionMode.atEnd));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Entregar rodada');
    final text = find.text('Você está na primeira questão em branco.');
    expect(
      tester.getTopLeft(text).dx,
      tester.getTopLeft(find.text('Faltam 3 questões')).dx,
    );
  });

  testWidgets('na correção, → na última questão não sai e voltar descarta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    await tester.pumpWidget(player.app(CorrectionMode.atEnd));
    await _tap(tester, 'Abrir treino');
    await _tap(tester, 'Entregar rodada');
    await _tap(tester, 'Entregar mesmo assim');
    await _tap(tester, 'Rever correção');
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }
    await _tap(tester, 'Ferramentas');
    await tester.enterText(find.byType(TextField), 'minha nota');
    await tester.pump();
    await tester.tap(find.byTooltip('Fechar ferramentas'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Enunciado 3'), findsOneWidget);
    expect(find.text('Correção'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Resultado'), findsOneWidget);
    await _tap(tester, 'Rever correção');
    await _tap(tester, 'Ferramentas');
    expect(find.text('minha nota'), findsNothing);
  });
}
