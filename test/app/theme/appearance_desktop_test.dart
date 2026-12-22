import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:efetivei/app/theme/appearance.dart';
import 'package:efetivei/app/theme/appearance_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Aparência personalizada em 1366 dp', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: AppearanceScreen(
          initial: Appearance(
            dark: true,
            tone: AppearanceTone.forest,
            button: AppearanceTone.forest,
            text: AppearanceTone.forest,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DesktopPage), findsOneWidget);
    expect(find.text('Prévia'), findsOneWidget);
    expect(find.text('Prévia · Alternativa marcada'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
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
