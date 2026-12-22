import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:efetivei/features/account/ui/account_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../account_test.dart' show FakeAccount;

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Conta conectada em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 768);
      addTearDown(tester.view.reset);
      final account = FakeAccount()..email = 'pessoa@example.com';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [accountProvider.overrideWithValue(account)],
          child: const MaterialApp(home: AccountScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('pessoa@example.com'), findsOneWidget);
      expect(find.text('Sair neste dispositivo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Minha conta em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: AccountScreen())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Minha conta'), findsOneWidget);
      expect(
        find.byType(DesktopPage),
        width >= 960 ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
