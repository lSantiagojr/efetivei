import 'package:efetivei/app/widgets/confetti.dart';
import 'package:efetivei/features/questions/ui/round_ending.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Resultado, movimento e conquista em $brightness', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 720);
      addTearDown(t.view.reset);
      Future<void> show(
        int correct, {
        bool reduced = false,
        bool fresh = true,
        bool? goal,
      }) => t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: SingleChildScrollView(
              child: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: reduced,
                  textScaler: const TextScaler.linear(2),
                ),
                child: RoundEnding(
                  key: UniqueKey(),
                  correct: correct,
                  total: 10,
                  firstName: 'Ana',
                  fresh: fresh,
                  goalReached: goal,
                ),
              ),
            ),
          ),
        ),
      );
      await show(6);
      expect(find.byType(Confetti), findsNothing);
      await show(7, goal: true);
      expect(find.byType(Confetti), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.text('7 de 10 acertos'), findsOneWidget);
      await show(10, fresh: false);
      expect(find.byType(Confetti), findsNothing);
      await show(10, reduced: true);
      expect(find.text('10 de 10 acertos'), findsOneWidget);
      expect(find.byType(Confetti), findsNothing);
      expect(find.textContaining('Ana, você acertou todas'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
