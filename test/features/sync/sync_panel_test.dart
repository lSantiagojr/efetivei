import 'dart:typed_data';

import 'package:efetivei/features/sync/domain/sync_controller.dart';
import 'package:efetivei/features/sync/domain/sync_engine.dart';
import 'package:efetivei/features/sync/ui/sync_panel.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Store implements SyncStore {
  SyncSettings value = (owner: null, enabled: false, lastSuccess: null);
  @override
  Future<SyncSettings> settings() async => value;
  @override
  Future<void> saveSettings(SyncSettings next) async => value = next;
  @override
  void validate(SyncRecord record, String owner) {}
  @override
  Future<List<SyncRecord>> merge(
    String owner,
    Map<String, SyncRecord> remote,
    void Function() checkAccount,
  ) async => [];
}

class _Drive implements SyncDrive {
  @override
  String? owner = 'google_a';
  @override
  bool get available => true;
  int authorized = 0;
  @override
  Future<void> authorize({required bool interactive}) async => authorized++;
  @override
  void clear() {}
  @override
  Future<List<SyncFile>> list(String owner) async => [];
  @override
  Future<Uint8List> read(String owner, SyncFile file) async => Uint8List(0);
  @override
  Future<void> write(String owner, String name, Uint8List bytes) async {}
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'consentimento e controles em 320 dp e texto 200% ($brightness)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 650);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final drive = _Drive();
        final controller = SyncController(
          SyncEngine(drive, _Store()),
          () => DateTime.utc(2026, 12, 16),
          beforeSync: () async {},
          afterMerge: () async {},
        );
        addTearDown(controller.dispose);
        await controller.load();
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: brightness,
              splashFactory: InkRipple.splashFactory,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [SyncPanel(controller)],
              ),
            ),
          ),
        );
        final enable = find.widgetWithText(FilledButton, 'Ligar sincronização');
        expect(tester.getSize(enable).height, greaterThanOrEqualTo(48));
        expect(
          tester.getSemantics(enable).label,
          contains('Ligar sincronização'),
        );
        expect(tester.widget<FilledButton>(enable).onPressed, isNotNull);
        Future<void> activate(Finder button) async {
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          final node = tester.getSemantics(button);
          expect(
            node.getSemanticsData().hasAction(SemanticsAction.tap),
            isTrue,
          );
          node.owner!.performAction(node.id, SemanticsAction.tap);
          await tester.pumpAndSettle();
        }

        await activate(enable);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(drive.authorized, 0);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.textContaining('Os enunciados do banco'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await activate(
          find.widgetWithText(FilledButton, 'Ativar e sincronizar'),
        );
        expect(drive.authorized, 1);
        expect(find.textContaining('Última sincronização'), findsOneWidget);
        expect(find.text('Sincronizar agora'), findsOneWidget);

        drive.owner = 'google_b';
        controller.identityChanged();
        await tester.pumpAndSettle();
        await activate(
          find.widgetWithText(FilledButton, 'Revisar troca de conta'),
        );
        expect(find.text('Juntar estudos com esta conta?'), findsOneWidget);
        await activate(find.widgetWithText(TextButton, 'Cancelar'));
        expect(drive.authorized, 1);
        await activate(
          find.widgetWithText(OutlinedButton, 'Desligar sincronização'),
        );
        expect(controller.enabled, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
