import 'dart:convert';

import 'package:efetivei/features/questions/ui/content_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _items = [
  (subject: 'pt', label: 'Português', topic: 'Crase'),
  (subject: 'pt', label: 'Português', topic: 'Regência'),
  (subject: 'mat', label: 'Matemática', topic: 'Frações'),
  (subject: 'mat', label: 'Matemática', topic: 'Equações'),
];

ContentKey _key(ContentItem item) => (subject: item.subject, topic: item.topic);

void main() {
  test('seleção imutável e JSON preservam assuntos independentes e todos', () {
    final selection = ContentSelection({
      'pt': {'Crase'},
      'mat': {'Frações'},
      'dir': null,
      'vazia': {},
    });
    final decoded = ContentSelection.fromJson(
      jsonDecode(jsonEncode(selection)),
    );
    expect(decoded.toJson(), selection.toJson());
    expect(decoded.filter(_items, _key), [_items[0], _items[2]]);
    expect(decoded.count(_items, _key), 2);
    expect(decoded.includes((subject: 'dir', topic: 'Qualquer')), isTrue);
    expect(() => decoded.subjects['pt']!.clear(), throwsUnsupportedError);
    expect(ContentSelection().count(_items, _key), 0);
  });

  testWidgets(
    'busca e escolhe um assunto em cada matéria mesmo com zero disponíveis',
    (tester) async {
      tester.view.physicalSize = const Size(320, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selection = ContentSelection();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => ContentPicker(
                items: _items,
                available: [_key(_items[1]), _key(_items[3])],
                selection: selection,
                onChanged: (value) => update(() => selection = value),
                goalSubjects: const {'pt'},
              ),
            ),
          ),
        ),
      );
      Future<void> choose(String query, String topic) async {
        await tester.enterText(find.byType(TextField), query);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(topic).hitTestable(),
          120,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text(topic));
        await tester.pumpAndSettle();
      }

      await choose('crase', 'Crase');
      await choose('fracoes', 'Frações');
      expect(selection.toJson(), {
        'pt': ['Crase'],
        'mat': ['Frações'],
      });
      expect(find.text('Seleção · 2 matérias · 0 questões'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Do meu objetivo').hitTestable(),
        -120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Do meu objetivo'));
      await tester.pumpAndSettle();
      expect(selection.toJson(), {'pt': null});
      await tester.tap(find.text('Tudo'));
      await tester.pumpAndSettle();
      expect(selection.toJson(), {'mat': null, 'pt': null});
      expect(find.text('Seleção · 2 matérias · 2 questões'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
