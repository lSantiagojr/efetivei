import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:efetivei/app/theme/appearance.dart';
import 'package:efetivei/app/theme/appearance_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Aparência em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: AppearanceScreen(initial: Appearance())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aparência'), findsOneWidget);
      expect(
        find.byType(DesktopPage),
        width >= 960 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
