import 'dart:convert';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/study/data/essay_drafts.dart';
import 'package:efetivei/features/study/domain/catalog.dart';
import 'package:efetivei/features/study/domain/essay_draft.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:efetivei/features/sync/data/sync_projection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rascunho literal, arquivo e estado ficam na chave privada', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final registry = ActionRegistry();
    registerEssayDrafts(registry, db);
    final key = essayKey('p', 'sala', 0);
    final draft = EssayDraft(topic: 0, minutes: 60)
      ..text = '    Início  meio  \n\n  fim  '
      ..fileMode = true
      ..zoom = 3
      ..filename = 'folha.png'
      ..file = Uint8List.fromList([1, 2, 3]);
    expect(
      await registry.run('essay.save', (key: key, value: draft.encode())),
      isA<ActionSuccess>(),
    );
    final result = await registry.run('essay.read', key) as ActionSuccess;
    final restored = EssayDraft.decode(result.value as String);
    expect(restored.text, draft.text);
    expect(restored.fileMode, isTrue);
    expect(restored.zoom, 3);
    expect(restored.filename, 'folha.png');
    expect(restored.file, [1, 2, 3]);
    expect(syncedPreference(key), isFalse);
    expect(key, isNot(essayKey('outro', 'sala', 0)));
    expect(key, isNot(essayKey('p', 'outra', 0)));
    expect(key, isNot(essayKey('p', 'sala', 1)));
  });

  testWidgets('folha mantém contagem, Tab, modo, rascunho e prazo', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.reset);
    final file = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMB/axSp/YAAAAASUVORK5CYII=',
    );
    final existing = EssayDraft(topic: 0, minutes: 60)
      ..filename = 'folha.png'
      ..file = file;
    final values = {essayKey('p', 'sala', 0): existing.encode()};
    final registry = ActionRegistry()
      ..register(
        AppAction<String, String?>(
          name: 'essay.read',
          validate: (_) => const [],
          execute: (key) => ActionSuccess(values[key]),
        ),
      )
      ..register(
        AppAction<({String key, String value}), bool>(
          name: 'essay.save',
          validate: (_) => const [],
          execute: (request) {
            values[request.key] = request.value;
            return const ActionSuccess(true);
          },
        ),
      );
    final start = DateTime(2026, 12, 22, 12);
    var now = start;
    final session = Session(registry, () => now, Random(1), () {});
    addTearDown(session.dispose);
    final room = Room(
      minutes: 60,
      deadline: start.add(const Duration(minutes: 63)),
      id: 'sala',
      profile: 'p',
    );
    Future<void> open() async {
      await tester.pumpWidget(
        StudyScope(
          session: session,
          child: MaterialApp(
            home: roomEssayView(room, entries('TEMAS')[0]['t'], start)!,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    await open();
    final field = find.byType(TextField);
    final config = tester.widget<TextField>(field);
    expect(config.autocorrect, isFalse);
    expect(config.enableSuggestions, isFalse);
    expect(config.spellCheckConfiguration?.spellCheckEnabled, isFalse);
    expect(config.textCapitalization, TextCapitalization.none);
    expect(config.smartDashesType, SmartDashesType.disabled);
    expect(config.smartQuotesType, SmartQuotesType.disabled);
    final paragraph = List.filled(22, 'palavras inteiras').join(' ');
    final input = 'Início  meio  $paragraph  \n\n fim  ';
    await tester.enterText(field, input);
    config.controller!.selection = const TextSelection.collapsed(offset: 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final literal = config.controller!.text;
    expect(literal, '    $input');
    final count = find.textContaining('de 30 linhas');
    final label = tester.widget<Text>(count).data;
    expect(int.parse(label!.split(' ').first), greaterThan(3));
    for (final tooltip in [
      'Diminuir letra',
      'Aumentar letra',
      'Aumentar letra',
      'Aumentar letra',
    ]) {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pump();
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Enviar arquivo'));
    await tester.pump();
    expect(field, findsNothing);
    expect(find.text('folha.png'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    await tester.tap(find.text('Digitar'));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, literal);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await open();
    expect(tester.widget<TextField>(field).controller!.text, literal);
    await tester.tap(find.text('Enviar arquivo'));
    await tester.pump();
    expect(find.text('folha.png'), findsOneWidget);
    await tester.tap(find.text('Digitar'));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, literal);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byTooltip('Carregar exemplo de redação'));
    await tester.pumpAndSettle();
    expect(find.text('Carregar exemplo?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, literal);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byTooltip('Carregar exemplo de redação'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isNot(literal));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byTooltip('Desfazer'));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, literal);
    now = start.add(const Duration(minutes: 60));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<TextField>(field).readOnly, isTrue);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar para a sala'),
          )
          .onPressed,
      isNotNull,
    );
    now = start.add(const Duration(minutes: 63));
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar para a sala'),
          )
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('sala no celular mantém entrega por foto', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    final now = DateTime(2026);
    final session = Session(ActionRegistry(), () => now, Random(1), () {});
    addTearDown(session.dispose);
    final room = Room(minutes: 60);
    await tester.pumpWidget(
      StudyScope(
        session: session,
        child: MaterialApp(
          home: roomEssayView(room, entries('TEMAS')[0]['t'], now)!,
        ),
      ),
    );
    expect(find.text('Digitar'), findsNothing);
    expect(find.text('Enviar arquivo'), findsNothing);
    await tester.scrollUntilVisible(find.text('Fotografar'), 300);
    expect(find.text('Fotografar'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Anexar foto'), 200);
    expect(find.text('Anexar foto'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
