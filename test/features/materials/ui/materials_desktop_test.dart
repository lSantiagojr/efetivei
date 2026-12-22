import 'package:efetivei/app/layout/desktop_page.dart';
import 'package:efetivei/core/drive/drive_client.dart';
import 'package:efetivei/features/materials/data/local_drive_authorization.dart';
import 'package:efetivei/features/materials/data/material_server.dart';
import 'package:efetivei/features/materials/domain/material.dart';
import 'package:efetivei/features/materials/domain/material_actions.dart';
import 'package:efetivei/features/materials/ui/material_providers.dart';
import 'package:http/testing.dart';
import 'package:efetivei/features/materials/ui/materials_screen.dart';
import 'package:efetivei/features/materials/ui/add_material_screen.dart';
import 'package:efetivei/features/materials/ui/material_detail_screen.dart';
import 'package:efetivei/features/materials/ui/shared_materials_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Store implements MaterialStore {
  _Store({this.empty = false});
  final bool empty;
  @override
  Stream<List<StudyMaterial>> watch() => Stream.value([
    for (var i = 1; !empty && i <= 3; i++)
      StudyMaterial(id: '$i', title: 'Material $i', size: 20),
  ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Biblioteca vazia em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 768);
      addTearDown(tester.view.reset);
      final actions = MaterialActions(
        _Store(empty: true),
        RpcMaterialServer(null),
        DriveClient(
          MockClient((_) async => throw StateError('sem rede')),
          const LocalDriveAuthorization(),
        ),
        (_) async {},
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [materialActionsProvider.overrideWithValue(actions)],
          child: const MaterialApp(home: MaterialsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Escolher PDF'),
        width >= 960 ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Adicionar PDF'),
        width < 960 ? findsOneWidget : findsNothing,
      );
      expect(find.text('Compartilhados comigo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [400.0, 1024.0, 1366.0, 1920.0]) {
    testWidgets('Materiais em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
      final actions = MaterialActions(
        _Store(),
        RpcMaterialServer(null),
        DriveClient(
          MockClient((_) async => throw StateError('sem rede')),
          const LocalDriveAuthorization(),
        ),
        (_) async {},
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [materialActionsProvider.overrideWithValue(actions)],
          child: const MaterialApp(home: MaterialsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Materiais'), findsOneWidget);
      if (width >= 960) {
        final first = tester.getTopLeft(find.text('Material 1'));
        final second = tester.getTopLeft(find.text('Material 2'));
        final third = tester.getTopLeft(find.text('Material 3'));
        expect(first.dy, second.dy);
        expect(second.dy, third.dy);
        expect(first.dx, lessThan(second.dx));
        expect(second.dx, lessThan(third.dx));
      }
      expect(
        find.byType(DesktopPage),
        width >= 960 ? findsOneWidget : findsNothing,
      );
      await tester.pumpWidget(
        MaterialApp(home: AddMaterialScreen(actions: actions)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Adicionar PDF'), findsOneWidget);
      expect(find.text('Escolher PDF'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        MaterialApp(
          home: MaterialDetailScreen(
            actions: actions,
            initial: const StudyMaterial(
              id: '1',
              title: 'Material 1',
              size: 20,
            ),
            friends: null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Material'), findsOneWidget);
      expect(find.text('Abrir PDF'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        MaterialApp(home: SharedMaterialsScreen(actions: actions)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Compartilhados comigo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
