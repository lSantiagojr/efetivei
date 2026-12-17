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

const _aliases = [
  (subject: 'a', label: 'Administração Estratégica', topic: 'Gestão'),
  (subject: 'b', label: 'Administração estratégica', topic: 'Gestão'),
  (subject: 'b', label: 'Administração estratégica', topic: 'Controle'),
  (subject: 'z', label: 'Arquivo', topic: 'Classificação'),
];

void main() {
  testWidgets('assunto agrupado preserva a seleção parcial dos IDs', (
    tester,
  ) async {
    var selection = ContentSelection({
      'a': {'Gestão'},
      'b': {'Controle'},
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => ContentPicker(
              items: _aliases,
              selection: selection,
              onChanged: (value) => update(() => selection = value),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'gestao');
    await tester.pumpAndSettle();
    final topic = find.widgetWithText(CheckboxListTile, 'Gestão');
    expect(tester.widget<CheckboxListTile>(topic).value, isNull);
    await tester.tap(topic);
    await tester.pumpAndSettle();
    expect(selection.toJson(), {
      'a': ['Gestão'],
      'b': ['Controle', 'Gestão'],
    });
    await tester.tap(topic);
    await tester.pumpAndSettle();
    expect(selection.toJson(), {
      'b': ['Controle'],
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('grupos e nomes equivalentes no tema ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selection = ContentSelection();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => ContentPicker(
                items: _aliases,
                selection: selection,
                goalSubjects: const {'b'},
                onChanged: (value) => update(() => selection = value),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Administração Estratégica'), findsOneWidget);
      expect(find.text('Administração estratégica'), findsNothing);
      final list = tester.widget<ListView>(find.byType(ListView));
      final children =
          (list.childrenDelegate as SliverChildListDelegate).children;
      final goalHeader = children.indexWhere(
        (widget) => widget is Text && widget.data == 'Do seu objetivo',
      );
      final otherHeader = children.indexWhere(
        (widget) =>
            widget is ExpansionTile &&
            widget.title is Text &&
            (widget.title as Text).data == 'Outras matérias',
      );
      expect(goalHeader, greaterThanOrEqualTo(0));
      expect(otherHeader, greaterThan(goalHeader));
      final scrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(ExpansionTile, 'Outras matérias'),
        100,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Arquivo'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Do meu objetivo').hitTestable(),
        -100,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Do meu objetivo'));
      await tester.pump();
      expect(selection.toJson(), {'a': null, 'b': null});
      expect(find.text('Seleção · 1 matéria · 3 questões'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'classificacao');
      await tester.pumpAndSettle();
      expect(find.text('Arquivo'), findsOneWidget);
      expect(find.text('Classificação'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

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
