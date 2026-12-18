import 'package:efetivei/app/theme/appearance.dart';
import 'package:efetivei/features/materials/ui/add_material_screen.dart';
import 'package:efetivei/features/materials/domain/material_actions.dart';
import 'package:efetivei/features/materials/data/local_drive_authorization.dart';
import 'package:efetivei/features/materials/data/material_server.dart';
import 'package:efetivei/features/materials/domain/material.dart';
import 'package:efetivei/core/drive/drive_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class _UnusedStore implements MaterialStore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('escolha do local em 320 dp e texto 200% (escuro: $dark)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      final actions = MaterialActions(
        _UnusedStore(),
        RpcMaterialServer(null),
        DriveClient(
          MockClient(
            (_) async => throw StateError('sem rede nestes controles'),
          ),
          const LocalDriveAuthorization(),
        ),
        (_) async {},
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: Appearance(dark: dark).buildTheme(dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
            home: AddMaterialScreen(actions: actions),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final text in ['Meu Drive', 'Só neste celular', 'Escolher PDF']) {
        expect(find.text(text), findsOneWidget);
        final button = find.ancestor(
          of: find.text(text),
          matching: find.byType(ButtonStyleButton),
        );
        final tile = text == 'Escolher PDF'
            ? find.widgetWithText(FilledButton, text)
            : find.widgetWithText(OutlinedButton, text);
        expect(
          tester.getSize(button.evaluate().isEmpty ? tile : button).height,
          greaterThanOrEqualTo(48),
        );
      }
      await tester.tap(find.text('Meu Drive'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }
}
