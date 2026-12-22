import 'package:efetivei/app/layout/breakpoints.dart';
import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:efetivei/app/layout/desktop_split.dart';
import 'package:efetivei/features/planner/ui/plan_exchange_screen.dart';
import 'package:efetivei/features/planner/ui/plan_setup_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Primeira rotina recebe os dias escolhidos e mostra o resumo', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: PlanSetupScreen(
          subjects: {'pt': 'Português'},
          initialMinutes: [30, 0, 30, 0, 30, 0, 0],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Distribuição da semana'), findsOneWidget);
    expect(
      find.text('1 h 30 min por semana · 4 dias de descanso'),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Rotina e compartilhamento em $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.reset);
      for (final (title, screen) in [
        (
          'Configurar rotina',
          const PlanSetupScreen(subjects: {'pt': 'Portugues'}),
        ),
        (
          'Compartilhar cronograma',
          PlanExchangeScreen(
            templateText: 'rotina',
            assistantPrompt: 'pedido',
            shareFile: (_) async {},
            pickFile: () async => null,
            validate: (_) => null,
          ),
        ),
        (
          'Prévia da semana',
          PlanPreviewScreen(
            content: (_) => const Text('Agenda'),
            footer: (_) => const Text('Aplicar cronograma'),
          ),
        ),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Padding(
                padding: EdgeInsets.only(
                  left: isDesktop(context) ? desktopMenuWidth(context) : 0,
                ),
                child: screen,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(
          find.byType(DesktopPage),
          width >= 960 ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(DesktopSplit),
          width >= 960 && screen is! PlanPreviewScreen
              ? findsOneWidget
              : findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
    });
  }
}
