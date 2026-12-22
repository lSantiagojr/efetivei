import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../stats_screen_test.dart' show showStats;

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Primeiro treino em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 768);
      addTearDown(tester.view.reset);
      await showStats(
        tester,
        count: 0,
        brightness: Brightness.light,
        scale: 1,
        withGoal: false,
      );
      expect(
        find.text('Fazer o primeiro treino'),
        width >= 960 ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Exemplo de gráfico · sem valores pessoais'),
        width >= 960 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Estatísticas em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await showStats(
        tester,
        count: 10,
        brightness: Brightness.light,
        scale: 1,
      );
      expect(find.text('Estatísticas'), findsOneWidget);
      if (width >= 960) {
        expect(
          tester.getTopLeft(find.text('Matérias do objetivo')).dx,
          lessThan(tester.getTopLeft(find.text('Por modalidade')).dx),
        );
      }
      expect(
        find.byType(DesktopPage),
        width >= 960 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
