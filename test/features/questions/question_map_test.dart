import 'package:efetivei/features/questions/ui/question_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('desktop map uses body font and scales cells with theme', (
    tester,
  ) async {
    final theme = ThemeData();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.copyWith(
          textTheme: theme.textTheme.copyWith(
            bodyLarge: const TextStyle(
              fontFamily: 'Body',
              fontSize: 24,
              height: 2,
            ),
            titleLarge: const TextStyle(fontFamily: 'Display', fontSize: 28),
          ),
        ),
        home: Scaffold(
          body: SizedBox(
            width: 440,
            height: 560,
            child: QuestionMap(
              desktop: true,
              states: const [QuestionMapState.unseen],
              currentIndex: 0,
              onSelect: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(
      tester.widget<Text>(find.text('Questões')).style!.fontFamily,
      'Body',
    );
    final cell = tester.widget<Text>(find.text('1'));
    expect(cell.style!.fontFamily, 'Body');
    expect(cell.style!.fontSize, 24);
    expect(cell.style!.height, 2);
    expect(tester.takeException(), isNull);
  });
  for (final total in [5, 20, 60, 120]) {
    for (final width in [336.0, 440.0, 596.0]) {
      testWidgets('compact map of $total questions at $width', (tester) async {
        var current = 0;
        late StateSetter update;
        await tester.binding.setSurfaceSize(const Size(1366, 768));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  height: 560,
                  child: StatefulBuilder(
                    builder: (context, setState) {
                      update = setState;
                      return QuestionMap(
                        desktop: true,
                        states: List.filled(total, QuestionMapState.unseen),
                        subjects: List.generate(
                          total,
                          (i) => 'Matéria ${i % 10}',
                        ),
                        currentIndex: current,
                        onSelect: (i) => setState(() => current = i),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 · Matéria 0'), findsOneWidget);
        expect(find.text('Matéria 1'), findsNothing);
        expect(
          tester.getTopLeft(find.text('1')).dy,
          tester.getTopLeft(find.text('2')).dy,
        );
        if (total == 5) {
          expect(
            tester.getTopLeft(find.text('1')).dy,
            tester.getTopLeft(find.text('5')).dy,
          );
        }
        update(() => current = total - 1);
        await tester.pumpAndSettle();
        expect(find.text('$total').hitTestable(), findsOneWidget);
        expect(
          find.text('$total · Matéria ${(total - 1) % 10}'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets('filter remains valid when its last pending item is confirmed', (
    tester,
  ) async {
    var state = QuestionMapState.pending;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              height: 560,
              width: 440,
              child: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return QuestionMap(
                    desktop: true,
                    currentIndex: 0,
                    states: [state, QuestionMapState.unseen],
                    subjects: const ['Português', 'Matemática'],
                    marked: const [true, false],
                    annotated: const [true, false],
                    onSelect: (_) {},
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<QuestionMapState>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A confirmar (1)'));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsNothing);
    update(() => state = QuestionMapState.answered);
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma questão neste filtro.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(DropdownButton<QuestionMapState>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar (1)'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('Questão 1, respondida.*Revisar.*Anotação')),
      findsOneWidget,
    );
    expect(find.text('2'), findsNothing);
  });
}
