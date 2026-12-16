import 'package:material_ui/material_ui.dart';

import 'contrast.dart';

abstract final class Illustration {
  static Color readableText(Color text, Color panel, {Color? overlay}) =>
      ensureContrast(
        text,
        overlay == null ? panel : Color.alphaBlend(overlay, panel),
      );

  static Color panelHint(ColorScheme colors) =>
      contrastRatio(colors.onSurfaceVariant, colors.primaryContainer) >=
          minimumTextContrast
      ? colors.onSurfaceVariant
      : colors.onPrimaryContainer;

  static const white = Color(0xffffffff);
  static const tones = [
    Color(0xff5243d9),
    Color(0xffbd501c),
    Color(0xff10776d),
    Color(0xffb73366),
    Color(0xff2761ae),
    Color(0xffb63038),
    Color(0xff93610a),
    Color(0xff7746c8),
  ];

  /// Fundo opaco com um toque de [color], para selos e painéis de destaque.
  static Color tint(ColorScheme c, Color color, [double alpha = .13]) =>
      Color.alphaBlend(color.withValues(alpha: alpha), c.surfaceContainerLow);

  static Color tone(ColorScheme c, int i) {
    final color = i == 0 ? c.primary : tones[i % tones.length];
    return c.brightness == Brightness.dark
        ? Color.lerp(color, white, .42)!
        : color;
  }
}
