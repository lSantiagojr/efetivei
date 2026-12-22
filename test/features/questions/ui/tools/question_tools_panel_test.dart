import 'package:efetivei/features/questions/ui/tools/question_tools_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'ruled notes follow the themed font and keep the footer visible',
    (tester) async {
      final controller = QuestionToolsController();
      final theme = ThemeData();
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme.copyWith(
            textTheme: theme.textTheme.copyWith(
              bodyLarge: const TextStyle(fontSize: 20, height: 1.6),
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SizedBox(
              width: 430,
              height: 580,
              child: QuestionToolsPanel(
                controller: controller,
                position: 0,
                subject: 'Português',
                topic: 'Crase',
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.style!.fontSize, 20);
      expect(field.style!.height, 1.6);
      expect(field.strutStyle!.fontSize, 20);
      expect(field.strutStyle!.height, 1.6);
      expect(
        find.text('Disponível até sair da correção.').hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );
  test(
    'map notification follows annotation presence instead of paper movement',
    () {
      final controller = QuestionToolsController();
      final paper = controller.paperAt(0);
      var notifications = 0;
      controller.addListener(() => notifications++);
      paper.move(const Offset(20, 40));
      paper.zoomBy(2, Offset.zero);
      expect(notifications, 0);
      final stroke = SketchStroke(SketchBrush.pen, 0, 3, [Offset.zero]);
      paper.addStroke(stroke);
      expect(notifications, 1);
      expect(controller.hasAnnotation(0), isTrue);
      paper.addStroke(stroke);
      paper.undo();
      expect(notifications, 1);
      paper.undo();
      expect(notifications, 2);
      expect(controller.hasAnnotation(0), isFalse);
      paper.redo();
      expect(notifications, 3);
      controller.discardAll();
      expect(controller.hasAnnotation(0), isFalse);
      controller.dispose();
    },
  );

  testWidgets('notas e traços pertencem à posição na rodada', (tester) async {
    final controller = QuestionToolsController();
    var position = 0;
    late StateSetter changePage;
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                changePage = setState;
                return Align(
                  alignment: Alignment.topRight,
                  child: SizedBox(
                    width: 460,
                    height: 650,
                    child: QuestionToolsPanel(
                      controller: controller,
                      position: position,
                      subject: position == 0 ? 'Português' : 'Matemática',
                      onClose: () {},
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Primeira\nnota');
    await tester.pump();
    expect(controller.noteAt(0), 'Primeira\nnota');
    expect(find.text('Salvo na rodada'), findsOneWidget);
    expect(find.text('Português'), findsOneWidget);
    changePage(() => position = 1);
    await tester.pumpAndSettle();
    expect(controller.noteAt(1), isEmpty);
    expect(find.text('Matemática'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Segunda');
    changePage(() => position = 0);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Primeira\nnota',
    );

    await tester.tap(find.text('Rascunho'));
    await tester.pumpAndSettle();
    final canvas = find.bySemanticsLabel('Folha de rascunho');
    await tester.drag(canvas, const Offset(35, 20));
    await tester.pumpAndSettle();
    expect(controller.paperAt(0).strokes, hasLength(1));
    expect(controller.paperAt(1).strokes, isEmpty);
    await tester.tap(find.byTooltip('Desfazer'));
    await tester.pumpAndSettle();
    expect(controller.paperAt(0).strokes, isEmpty);
    await tester.tap(find.byTooltip('Refazer'));
    await tester.pumpAndSettle();
    expect(controller.paperAt(0).strokes, hasLength(1));
    await tester.tap(find.text('Limpar'));
    await tester.pumpAndSettle();
    expect(controller.paperAt(0).strokes, isEmpty);
    await tester.tap(find.byTooltip('Desfazer'));
    await tester.pumpAndSettle();
    expect(controller.paperAt(0).strokes, hasLength(1));

    controller.discardAll();
    await tester.pump();
    expect(controller.noteAt(0), isEmpty);
    expect(controller.noteAt(1), isEmpty);
    expect(controller.paperAt(0).strokes, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  test('zoom limitado e ancorado no cursor', () {
    final controller = QuestionToolsController();
    final paper = controller.paperAt(0);
    const cursor = Offset(80, 64);
    final point = paper.toPaper(cursor);
    for (var i = 0; i < 20; i++) {
      paper.zoomBy(1.25, cursor);
    }
    expect(paper.zoom, 4);
    expect(paper.toPaper(cursor).dx, closeTo(point.dx, .001));
    expect(paper.toPaper(cursor).dy, closeTo(point.dy, .001));
    for (var i = 0; i < 20; i++) {
      paper.zoomBy(.8, cursor);
    }
    expect(paper.zoom, .5);
    paper.recenter();
    expect(paper.zoom, 1);
    expect(paper.offset, Offset.zero);
    controller.dispose();
  });
}
