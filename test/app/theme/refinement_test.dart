import 'dart:convert';

import 'package:efetivei/app/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:efetivei/app/theme/adaptive_layout.dart';
import 'package:efetivei/app/theme/appearance.dart';
import 'package:efetivei/app/theme/illustrations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final tone in AppearanceTone.values) {
    for (final dark in [false, true]) {
      test('Contraste ${tone.name} dark=$dark', () {
        final theme = const Appearance().withPreset(tone).buildTheme(dark);
        final c = theme.colorScheme;
        void check(
          Color original,
          Color actual,
          Color background, [
          double minimum = 4.5,
        ]) {
          final value = contrastRatio(actual, background);
          expect(value, greaterThanOrEqualTo(minimum));
          if (contrastRatio(original, background) >= minimum) {
            expect(actual, original);
          }
        }

        for (final index in [5, 1, 0]) {
          final ink = Illustration.tone(c, index);
          final panel = index == 5
              ? Illustration.tint(c, ink)
              : c.surfaceContainerLow;
          final overlay = ink.withValues(alpha: .12);
          check(
            ink,
            Illustration.readableText(ink, panel, overlay: overlay),
            Color.alphaBlend(overlay, panel),
          );
          if (index == 5) {
            check(
              c.onSurfaceVariant,
              Illustration.readableText(c.onSurfaceVariant, panel),
              panel,
            );
          }
        }
        check(
          c.onSurfaceVariant,
          Illustration.panelHint(c),
          c.primaryContainer,
        );
        final outline =
            theme.inputDecorationTheme.enabledBorder!.borderSide.color;
        expect(outline, c.outline);
        final old = Color.lerp(c.outlineVariant, c.onSurfaceVariant, .55)!;
        for (final background in [c.surfaceContainerLow, c.surface]) {
          check(old, outline, background, 3);
        }
      });
    }
  }
  testWidgets('Título e ações se ajustam à largura e à escala', (tester) async {
    await tester.runAsync(() async {
      final manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
      for (final family in [AppTheme.bodyFont, AppTheme.displayFont]) {
        final fonts =
            manifest.firstWhere((entry) => entry['family'] == family)['fonts']
                as List;
        final loader = FontLoader(family);
        for (final font in fonts) {
          loader.addFont(rootBundle.load(font['asset'] as String));
        }
        await loader.load();
      }
    });
    for (final large in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: const Appearance().buildTheme(false),
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(large ? 2 : 1)),
            child: Scaffold(
              body: Column(
                children: [
                  SizedBox(width: 184, child: questionTitle(1, 20)),
                  SizedBox(
                    width: large ? 280 : 320,
                    child: actionPair(
                      OutlinedButton(
                        onPressed: () {},
                        child: const Text('Cancelar'),
                      ),
                      FilledButton(
                        onPressed: () {},
                        child: const Text('Salvar'),
                      ),
                      12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text(large ? '1/20' : 'Questão 1 de 20'), findsOneWidget);
      final cancel = tester.getCenter(find.text('Cancelar'));
      final save = tester.getCenter(find.text('Salvar'));
      expect(cancel.dy < save.dy, large);
      final lineHeight = const Appearance()
          .buildTheme(false)
          .textTheme
          .labelLarge!;
      expect(
        tester.getSize(find.text('Cancelar')).height,
        lessThanOrEqualTo(
          (lineHeight.fontSize! * lineHeight.height! * (large ? 2 : 1)).ceil(),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
