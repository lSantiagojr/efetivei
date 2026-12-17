import 'package:efetivei/features/planner/domain/availability.dart';
import 'package:efetivei/features/planner/ui/widgets/study_availability_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('horários simples preservam minutos e dias de descanso', () {
    for (final minutes in studyDurationOptions) {
      final daily = [minutes, 0, minutes, 0, minutes, minutes, 0];
      final simple = simpleAvailabilityFrom(daily)!;
      expect(simple.minutes, minutes);
      expect(simple.restDays, {1, 3, 6});
      expect(expandAvailability(simple), daily);
    }
    final paused = List.filled(7, 0);
    expect(expandAvailability(simpleAvailabilityFrom(paused)!), paused);
    expect(simpleAvailabilityFrom([30, 45, 0, 0, 0, 0, 0]), isNull);
    expect(simpleAvailabilityFrom([37, 37, 0, 0, 0, 0, 0]), isNull);
    expect(simpleAvailabilityFrom([null, 45, 0, 0, 0, 0, 0]), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'abre preenchido e alterna sem perder horários em $brightness',
      (t) async {
        List<int?>? changed;
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: SingleChildScrollView(
                child: StudyAvailabilityEditor(
                  initial: const [90, 0, 90, 90, 90, 0, 0],
                  onChanged: (value) => changed = value,
                ),
              ),
            ),
          ),
        );

        Future<void> tap(String label) async {
          final finder = find.text(label).last;
          await t.ensureVisible(finder);
          await t.tap(finder);
          await t.pumpAndSettle();
        }

        FilterChip chip(String label) =>
            t.widget(find.widgetWithText(FilterChip, label));
        final duration = find.byType(DropdownButton<int>);
        final fields = find.byType(TextField);
        final dropdown = t.widget<DropdownButton<int>>(duration);
        expect(dropdown.value, 90);
        expect(dropdown.items!.map((item) => item.value), studyDurationOptions);
        expect(chip('Ter').selected, isTrue);
        expect(chip('Seg').selected, isFalse);
        await tap('Seg');
        await tap('Ter');
        expect(changed, [0, 90, 90, 90, 90, 0, 0]);
        await tap('1 h 30');
        await tap('2 h 30');
        expect(changed, [0, 150, 150, 150, 150, 0, 0]);

        await tap('Mais detalhes: ajustar dia a dia');
        expect(
          t
              .widgetList<TextField>(fields)
              .map((field) => field.controller!.text),
          ['0', '150', '150', '150', '150', '0', '0'],
        );
        await tap('Voltar para o modo simples');
        expect(t.widget<DropdownButton<int>>(duration).value, 150);
        expect(chip('Seg').selected, isTrue);
        expect(chip('Ter').selected, isFalse);
      },
    );
  }

  testWidgets('horário misto abre detalhado e pede confirmação para igualar', (
    t,
  ) async {
    List<int?>? changed;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StudyAvailabilityEditor(
              initial: const [37, 90, 0, 42, 90, 0, 0],
              onChanged: (value) => changed = value,
            ),
          ),
        ),
      ),
    );
    final fields = find.byType(TextField);
    expect(t.widget<TextField>(fields.first).controller!.text, '37');
    final back = find.text('Voltar para o modo simples');
    await t.tap(back);
    await t.pumpAndSettle();
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(changed, isNull);
    expect(t.widget<TextField>(fields.at(3)).controller!.text, '42');
    await t.tap(back);
    await t.pumpAndSettle();
    await t.tap(find.text('Usar modo simples'));
    await t.pumpAndSettle();
    expect(fields, findsNothing);
    expect(changed, [90, 90, 0, 90, 90, 0, 0]);
  });
}
