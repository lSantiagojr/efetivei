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
    expect(jsonDecode(result.value as String), isNot(contains('file')));
    final fileKey = essayFileKey(key);
    expect(
      await registry.run('essay.save', (
        key: fileKey,
        value: draft.encodeFile(),
      )),
      isA<ActionSuccess>(),
    );
    final attachment =
        await registry.run('essay.read', fileKey) as ActionSuccess;
    final restored = EssayDraft.decode(result.value as String)
      ..restoreFile(attachment.value as String);
    expect(syncedPreference(fileKey), isFalse);
    expect(restored.text, draft.text);
    expect(restored.fileMode, isTrue);
    expect(restored.zoom, 3);
    expect(restored.filename, 'folha.png');
    expect(restored.file, [1, 2, 3]);
    final legacy = EssayDraft.decode(
      jsonEncode({
        ...jsonDecode(draft.encode()) as Map<String, dynamic>,
        'filename': 'folha.png',
        'file': base64Encode(draft.file!),
      }),
    );
    expect(legacy.file, [1, 2, 3]);
    expect(jsonDecode(legacy.encode()), isNot(contains('file')));
    expect(legacy.encodeFile(), draft.encodeFile());
    expect(syncedPreference(key), isFalse);
    expect(key, isNot(essayKey('outro', 'sala', 0)));
    expect(key, isNot(essayKey('p', 'outra', 0)));
    expect(key, isNot(essayKey('p', 'sala', 1)));
    expect(await registry.run('essay.discard', key), isA<ActionSuccess>());
    expect((await registry.run('essay.read', key) as ActionSuccess).value, '');
    expect(
      (await registry.run('essay.read', fileKey) as ActionSuccess).value,
      '',
    );
    expect(essayFileSizeAllowed(10 * 1024 * 1024), isTrue);
    expect(essayFileSizeAllowed(10 * 1024 * 1024 + 1), isFalse);
    expect(newestEssayTopic('0', essayTopicPointer(1, 10)), 1);
    expect(
      newestEssayTopic(essayTopicPointer(2, 20), essayTopicPointer(1, 10)),
      2,
    );
    expect(newestEssayTopic(null, essayTopicPointer(1, 10)), 1);
  });

  test('copia mais recente vence e rascunho invalido e detectado', () {
    final stored = EssayDraft(topic: 0, minutes: 60)
      ..text = ' antigo '
      ..savedAt = 10;
    final backup = EssayDraft(topic: 0, minutes: 60)
      ..text = ' novo  \n'
      ..savedAt = 11;
    expect(
      EssayDraft.newest(stored.encode(), backup.encode())!.text,
      backup.text,
    );
    expect(
      EssayDraft.newest(backup.encode(), stored.encode())!.text,
      backup.text,
    );
    expect(EssayDraft.newest(stored.encode(), '{')!.text, stored.text);
    expect(EssayDraft.newest('{}', backup.encode())!.text, backup.text);
    expect(() => EssayDraft.newest('{}', null), throwsA(anything));
    expect(
      () => EssayDraft.decode((stored..zoom = 4).encode()),
      throwsFormatException,
    );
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
    final key = essayKey('p', 'sala', 0);
    final values = {
      key: existing.encode(),
      essayFileKey(key): existing.encodeFile(),
    };
    var attachmentWrites = 0;
    var failNext = false;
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
            if (failNext) {
              failNext = false;
              throw StateError('Falha simulada');
            }
            if (request.key == essayFileKey(key)) attachmentWrites++;
            values[request.key] = request.value;
            return const ActionSuccess(true);
          },
        ),
      )
      ..register(
        AppAction<String, bool>(
          name: 'essay.discard',
          validate: (_) => const [],
          execute: (key) {
            values[key] = '';
            values[essayFileKey(key)] = '';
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
    await tester.enterText(field, '   \n');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Guardar para a sala'),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(field, 'a' * 30);
    await tester.pump();
    final boundary = tester
        .state<EditableTextState>(find.byType(EditableText))
        .renderEditable;
    final last = boundary.getLocalRectForCaret(const TextPosition(offset: 30));
    final top = boundary.getLocalRectForCaret(const TextPosition(offset: 0));
    final actualLines = ((last.top - top.top) / 30).round() + 1;
    expect(actualLines, 2);
    expect(find.text('$actualLines de 30 linhas'), findsOneWidget);
    final paragraph = List.filled(22, 'palavras inteiras').join(' ');
    final input = 'Início  meio  $paragraph  \n\n fim  ';
    await tester.enterText(field, input);
    config.controller!.selection = const TextSelection.collapsed(offset: 0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final literal = config.controller!.text;
    expect(literal, '        $input');
    final count = find.textContaining('de 30 linhas');
    final label = tester.widget<Text>(count).data;
    final editable = tester
        .state<EditableTextState>(find.byType(EditableText))
        .renderEditable;
    final caret = editable.getLocalRectForCaret(
      TextPosition(offset: literal.length),
    );
    final first = editable.getLocalRectForCaret(const TextPosition(offset: 0));
    expect(
      int.parse(label!.split(' ').first),
      ((caret.top - first.top) / 30).round() + 1,
    );
    failNext = true;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.textContaining('Falha ao salvar'), findsOneWidget);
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
    await tester.tap(find.text('Remover'));
    await tester.pumpAndSettle();
    expect(find.text('Remover arquivo?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('folha.png'), findsOneWidget);
    expect(attachmentWrites, 0);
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
    await tester.tap(find.text('Remover'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(values[essayFileKey(key)], '');
    expect(attachmentWrites, 1);
    expect(find.textContaining('Salvo agora'), findsOneWidget);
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
    final formatter = tester.widget<TextField>(field).inputFormatters!.single;
    final old = TextEditingValue(text: literal);
    final selected = old.copyWith(
      selection: const TextSelection(baseOffset: 0, extentOffset: 4),
    );
    expect(formatter.formatEditUpdate(old, selected), selected);
    expect(
      formatter.formatEditUpdate(old, selected.copyWith(text: 'alterado')),
      old,
    );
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
    values[key] = '{}';
    await open();
    expect(find.text('Descartar rascunho'), findsOneWidget);
    await tester.tap(find.text('Descartar rascunho'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(values[key], '{}');
    await tester.tap(find.text('Descartar rascunho'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(values[essayFileKey(key)], '');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('oficina usa perfil local mesmo com troca de conta', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.reset);
    final key = essayKey('local', 'solo', 0);
    final pointer = essayKey('local', 'solo', null);
    final values = {
      pointer: '0',
      key: (EssayDraft(
        topic: 0,
        minutes: 60,
      )..text = 'rascunho local').encode(),
    };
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
    var account = 'conta@example.com';
    final session = Session(
      registry,
      () => DateTime(2026),
      Random(1),
      () {},
      essayProfile: () => account,
    );
    addTearDown(session.dispose);
    await tester.pumpWidget(
      StudyScope(
        session: session,
        child: MaterialApp(home: Scaffold(body: studyView(StudyTab.praticar))),
      ),
    );
    await tester.pumpAndSettle();
    final workshop = find.text('Redação');
    await tester.ensureVisible(workshop);
    await tester.tap(workshop);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retomar redação'));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, 'rascunho local');
    account = 'outra@example.com';
    await tester.enterText(field, ' texto atualizado ');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(EssayDraft.decode(values[key]!).text, ' texto atualizado ');
    expect(values.keys, everyElement(isIn([key, pointer])));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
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
