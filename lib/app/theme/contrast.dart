import 'package:material_ui/material_ui.dart';

/// Minimum contrast for text, including the label drawn on buttons (WCAG AA).
const double minimumTextContrast = 4.5;

/// WCAG contrast ratio between two opaque colors, from 1 to 21.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final light = la > lb ? la : lb;
  final dim = la > lb ? lb : la;
  return (light + 0.05) / (dim + 0.05);
}

/// Returns [foreground], moved toward black or white only as far as needed to
/// reach [minimum] contrast against [background].
Color ensureContrast(
  Color foreground,
  Color background, {
  double minimum = minimumTextContrast,
}) {
  if (contrastRatio(foreground, background) >= minimum) return foreground;
  const black = Color(0xFF000000);
  const white = Color(0xFFFFFFFF);
  final target =
      contrastRatio(black, background) >= contrastRatio(white, background)
      ? black
      : white;
  for (var step = 1; step <= 20; step++) {
    final candidate = Color.lerp(foreground, target, step / 20)!;
    if (contrastRatio(candidate, background) >= minimum) return candidate;
  }
  return target;
}
