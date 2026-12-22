import 'package:efetivei/app/theme/app_theme.dart';
import 'package:efetivei/features/questions/ui/assistant/explain_with_assistant_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _question = AssistantQuestion(
  passage: 'Texto de apoio.\nSegunda linha.',
  prompt: 'Qual é a alternativa correta?',
  alternatives: {'A': 'Primeira', 'B': 'Segunda'},
  selectedAnswer: 'A',
  correctAnswer: 'B',
);

const _request = '''Explique a questão e compare minha resposta com o gabarito.
Texto de apoio.
Segunda linha.
Qual é a alternativa correta?
A) Primeira
B) Segunda
Minha resposta — A
Gabarito — B''';

const _launcher = MethodChannel('plugins.flutter.io/url_launcher');

Future<void> _openTestPage(WidgetTester tester, double width) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 768);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: const Scaffold(
        body: Center(child: ExplainWithAssistantButton(question: _question)),
      ),
    ),
  );
  await tester.tap(find.text('Explicar com meu assistente'));
  await tester.pumpAndSettle();
}

void main() {
  test('Pedido contém todos os dados da questão em português', () {
    expect(_question.request, _request);
    const blank = AssistantQuestion(
      prompt: 'Verdadeiro ou falso?',
      alternatives: {'C': 'Certo', 'E': 'Errado'},
      selectedAnswer: null,
      correctAnswer: 'C',
    );
    expect(blank.request, contains('Minha resposta — em branco'));
    expect(blank.request, contains('Gabarito — C'));
    expect(blank.request, contains('C) Certo\nE) Errado'));
  });

  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Pedido visível em $width dp', (tester) async {
      await _openTestPage(tester, width);
      expect(find.byType(Dialog), width >= 960 ? findsOneWidget : findsNothing);
      expect(
        find.byType(BottomSheet),
        width < 960 ? findsOneWidget : findsNothing,
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, _request);
      expect(field.readOnly, isTrue);
      for (final name in ['ChatGPT', 'Claude', 'Gemini']) {
        expect(find.text(name), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });
  }

  testWidgets('Copia antes de abrir cada assistente', (tester) async {
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        calls.add(call.arguments['text'] as String);
      }
      return null;
    });
    messenger.setMockMethodCallHandler(_launcher, (call) async {
      calls.add(call.arguments['url'] as String);
      return true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(_launcher, null);
    });
    await _openTestPage(tester, 1366);
    for (final entry in const {
      'ChatGPT': 'https://chatgpt.com/',
      'Claude': 'https://claude.ai/',
      'Gemini': 'https://gemini.google.com/',
    }.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(calls, [_request, entry.value]);
      expect(find.text('Pedido copiado. Cole na conversa.'), findsOneWidget);
      calls.clear();
    }
  });

  testWidgets('Falha na cópia seleciona o pedido para cópia manual', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    String? url;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(code: 'clipboard_denied');
      }
      return null;
    });
    messenger.setMockMethodCallHandler(_launcher, (call) async {
      url = call.arguments['url'] as String;
      return false;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(_launcher, null);
    });
    await _openTestPage(tester, 400);
    await tester.tap(find.text('Claude'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode!.hasFocus, isTrue);
    expect(field.controller!.selection.textInside(_request), _request);
    expect(url, 'https://claude.ai/');
    expect(find.textContaining('Copie o texto selecionado'), findsOneWidget);
    expect(
      find.textContaining('Não foi possível abrir Claude'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
