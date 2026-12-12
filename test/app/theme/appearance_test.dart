import 'package:efetivei/app/theme/app_theme.dart';
import 'package:efetivei/app/theme/appearance.dart';
import 'package:efetivei/app/theme/appearance_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Appearance', () {
    test('padrão é Ritmo claro e preserva AppTheme', () {
      const value = Appearance();
      expect(value.dark, isFalse);
      expect(value.tone, AppearanceTone.ritmo);
      expect(value.buildTheme(false), same(AppTheme.light));
      expect(value.buildTheme(true), same(AppTheme.dark));
    });

    test('decode aceita nulo, inválido e legados', () {
      for (final source in [null, '', '{', '[1]', '42', '{"tone":7}']) {
        expect(Appearance.decode(source), const Appearance());
      }
      expect(Appearance.decode('dark'), const Appearance(dark: true));
      expect(Appearance.decode('light'), const Appearance());
      expect(Appearance.decode('"dark"'), const Appearance(dark: true));
      expect(
        Appearance.decode('{"dark":true,"button":"x","font":"serif"}'),
        const Appearance(dark: true, font: AppearanceFont.serif),
      );
    });

    test('encode e decode fazem ida e volta', () {
      const value = Appearance(
        dark: true,
        tone: AppearanceTone.forest,
        button: AppearanceTone.berry,
        text: AppearanceTone.ocean,
        font: AppearanceFont.monospace,
      );
      expect(Appearance.decode(value.encode()), value);
      expect(
        const Appearance().copyWith(dark: true).copyWith(),
        const Appearance(dark: true),
      );
    });

    test('todas as combinações mantêm contraste seguro', () {
      for (final dark in [false, true]) {
        for (final tone in AppearanceTone.values) {
          for (final button in AppearanceTone.values) {
            for (final text in AppearanceTone.values) {
              final theme = Appearance(
                tone: tone,
                button: button,
                text: text,
                font: AppearanceFont.serif,
              ).buildTheme(dark);
              final c = theme.colorScheme;
              final r = theme.extension<RitmoTokens>()!;
              final label = '$dark $tone $button $text';
              expect(
                theme.brightness,
                dark ? Brightness.dark : Brightness.light,
              );
              expect(
                contrastRatio(c.onPrimary, c.primary),
                greaterThanOrEqualTo(4.5),
                reason: label,
              );
              expect(
                contrastRatio(c.onSurface, c.surface),
                greaterThanOrEqualTo(4.5),
                reason: label,
              );
              expect(
                contrastRatio(c.onSurface, c.surfaceContainerLow),
                greaterThanOrEqualTo(4.5),
                reason: label,
              );
              expect(
                contrastRatio(c.onSurfaceVariant, c.surface),
                greaterThanOrEqualTo(4.5),
                reason: label,
              );
              expect(
                contrastRatio(c.onPrimaryContainer, c.primaryContainer),
                greaterThanOrEqualTo(4.5),
                reason: label,
              );
              expect(
                contrastRatio(r.onHighlight, r.highlight),
                greaterThanOrEqualTo(4.5),
                reason: label,
              );
              expect(theme.textTheme.bodyMedium?.fontFamily, 'serif');
            }
          }
        }
      }
    });

    test('botão e texto são escolhas separadas', () {
      final theme = const Appearance(
        button: AppearanceTone.forest,
        text: AppearanceTone.terracotta,
      ).buildTheme(false);
      expect(theme.colorScheme.primary, AppearanceTone.forest.lightAccent);
      expect(theme.colorScheme.onSurface, AppearanceTone.terracotta.lightText);
      expect(theme.textTheme.bodyMedium?.fontFamily, isNot('monospace'));
    });
  });

  group('AppearanceScreen', () {
    Future<List<Object?>> open(WidgetTester tester, Appearance initial) async {
      final results = <Object?>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => results.add(
                  await Navigator.push<Appearance>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AppearanceScreen(initial: initial),
                    ),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('salvar devolve escolhas e prévia muda localmente', (
      tester,
    ) async {
      final results = await open(tester, const Appearance());
      await tester.tap(find.text('Escuro'));
      await tester.pumpAndSettle();
      final preview = Theme.of(tester.element(find.text('Continuar estudo')));
      expect(preview.brightness, Brightness.dark);

      await tester.scrollUntilVisible(find.text('Monoespaçada'), 200);
      await tester.tap(find.text('Monoespaçada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(results, [
        const Appearance(dark: true, font: AppearanceFont.monospace),
      ]);
    });

    testWidgets('cancelar não devolve alteração', (tester) async {
      final results = await open(tester, const Appearance());
      await tester.tap(find.text('Oceano').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(results, [null]);
    });

    testWidgets('restaurar padrão volta ao Ritmo claro', (tester) async {
      final results = await open(
        tester,
        const Appearance(dark: true, tone: AppearanceTone.berry),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restaurar padrão'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(results, [const Appearance()]);
    });

    testWidgets('320px, texto grande e alvos de 48dp', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await open(tester, const Appearance());
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });
  });
}
