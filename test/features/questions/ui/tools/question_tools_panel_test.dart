import 'package:efetivei/features/questions/ui/tools/question_tools_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('notas e traços pertencem à posição na rodada', (tester) async {
    final controller = QuestionToolsController();
    var position = 0;
    late StateSetter changePage;
    await tester.binding.setSurfaceSize(const Size(1366, 768));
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
    expect(controller.noteAt(0), 'Primeira\nnota');
    changePage(() => position = 1);
    await tester.pumpAndSettle();
    expect(controller.noteAt(1), isEmpty);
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
    await tester.binding.setSurfaceSize(null);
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
