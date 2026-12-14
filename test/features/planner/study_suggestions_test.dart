import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/questions/data/practice_store.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('revisar cartões abre apenas o tópico sugerido', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final registry = ActionRegistry();
    registry.register(
      AppAction<bool, PracticeSnapshot>(
        name: 'practice.open',
        validate: (_) => const [],
        execute: (_) async => ActionSuccess(PracticeSnapshot([], [])),
      ),
    );
    registry.register(
      AppAction<String, String>(
        name: 'study.select',
        validate: (_) => const [],
        execute: (v) async => ActionSuccess(v),
      ),
    );
    var now = DateTime(2026, 12, 1);
    final session = Session(
      registry,
      () => now,
      Random(1),
      () => fail('erro ao salvar'),
    );
    for (var d = 1; d <= 3; d++) {
      now = DateTime(2026, 12, d, 8);
      for (var i = 0; i < 5; i++) {
        session.card(false, subject: 'pt', topic: 'Crase');
      }
    }
    await session.saved;
    await tester.pumpWidget(
      StudyScope(
        session: session,
        child: const MaterialApp(home: Scaffold(body: StudySuggestions())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Português · Crase'), findsOneWidget);
    await tester.tap(find.text('Revisar cartões'));
    await tester.pumpAndSettle();
    expect(find.text('Cartão 1 de 1'), findsOneWidget);
    expect(find.text('Há crase antes de palavra masculina?'), findsOneWidget);
  });
}
