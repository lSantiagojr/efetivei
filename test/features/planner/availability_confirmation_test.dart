import 'package:efetivei/features/planner/domain/plan_routine.dart';
import 'package:efetivei/features/planner/ui/plan_setup_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('confirma 10 h ou mais em $brightness', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 740);
      addTearDown(t.view.reset);
      PlanRoutine? routine;
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  routine = await Navigator.of(context).push<PlanRoutine>(
                    MaterialPageRoute(
                      builder: (_) => const PlanSetupScreen(subjects: {}),
                    ),
                  );
                },
                child: const Text('Abrir rotina'),
              ),
            ),
          ),
        ),
      );

      Future<void> tap(String text) async {
        await t.pumpAndSettle();
        final target = find.text(text);
        if (text == 'Ver prévia') {
          final scroll = t.state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(SingleChildScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          scroll.position.jumpTo(scroll.position.maxScrollExtent);
          await t.pumpAndSettle();
        }
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await tap('Abrir rotina');
      await tap('Mais detalhes: ajustar dia a dia');
      final fields = find.byType(TextField);
      await t.ensureVisible(fields.first);
      await t.enterText(fields.at(0), '600');
      await t.enterText(fields.at(1), '1440');
      await t.enterText(fields.at(2), '599');
      FocusManager.instance.primaryFocus?.unfocus();
      await tap('Ver prévia');
      expect(routine, isNull);
      expect(find.textContaining('Segunda-feira, Terça-feira'), findsOneWidget);
      expect(find.textContaining('Quarta-feira.'), findsNothing);
      expect(t.takeException(), isNull);
      await tap('Ajustar');
      expect(t.widget<TextField>(fields.at(1)).controller!.text, '1440');
      await tap('Ver prévia');
      await tap('Manter horários');
      expect(routine?.profile.dailyMinutes.take(3), [600, 1440, 599]);
      expect(t.takeException(), isNull);
    });
  }
}
