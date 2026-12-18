import 'package:efetivei/features/questions/domain/subject_performance.dart';
import 'package:efetivei/features/questions/ui/widgets/subject_report.dart';
import 'package:efetivei/features/questions/ui/widgets/answer_summary.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('classifica pelo aproveitamento real, inclusive nos limites', () {
    Performance band(int hits) =>
        (label: '', correct: hits, total: 1000).performance;
    expect(band(399), Performance.review);
    expect(band(400), Performance.attention);
    expect(band(699), Performance.attention);
    expect(band(700), Performance.strong);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'ordena por aproveitamento, sinaliza faixas e separa anuladas · escuro $dark',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: const Scaffold(
              body: Column(
                children: [
                  SubjectReport([
                    (label: 'História', correct: 7, total: 10),
                    (label: 'Inglês', correct: 0, total: 0),
                    (label: 'Português', correct: 1, total: 5),
                    (label: 'Matemática', correct: 2, total: 5),
                  ]),
                  AnswerSummary(
                    wrong: 3,
                    blank: 2,
                    guessed: 1,
                    guessedCorrect: 1,
                    annulled: 1,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Mandou bem em História! Bora revisar Português?'),
          findsOneWidget,
        );
        expect(find.text('Inglês · Sem questões válidas'), findsOneWidget);
        final bars = tester
            .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .toList();
        expect(bars.map((b) => b.value), [.2, .4, .7]);
        expect(bars.map((b) => b.color).toSet(), hasLength(3));
        for (final (i, icon, percent) in [
          (0, Icons.cancel_outlined, '20%'),
          (1, Icons.warning_amber_rounded, '40%'),
          (2, Icons.check_circle_outline, '70%'),
        ]) {
          final status = find.descendant(
            of: find.byType(SubjectReport),
            matching: find.byIcon(icon),
          );
          expect(tester.widget<Icon>(status).color, bars[i].color);
          expect(
            tester.getCenter(status).dx,
            greaterThan(tester.getCenter(find.text(percent)).dx),
          );
        }
        Offset center(String label) => tester.getCenter(find.text(label));
        expect(center('Erros: 3').dy, center('Em branco: 2').dy);
        expect(center('Chutes: 1').dy, center('Chutes certos: 1').dy);
        expect(center('Anuladas: 1').dy, greaterThan(center('Chutes: 1').dy));
      },
    );
  }
}
