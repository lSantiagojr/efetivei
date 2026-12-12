import 'package:material_ui/material_ui.dart';

@immutable
final class RitmoTokens extends ThemeExtension<RitmoTokens> {
  const RitmoTokens({
    required this.completedContainer,
    required this.onCompletedContainer,
    required this.highlight,
    required this.onHighlight,
  });

  static const double spacingUnit = 4;
  static const double columnGap = 12;
  static const double sectionGap = 16;
  static const double pageInset = 20;
  static const double minimumTapSize = 48;
  static const double actionHeight = 52;
  static const double actionRadius = 15;
  static const double optionRadius = 16;
  static const double highlightRadius = 24;
  static const double progressHeight = 6;

  final Color completedContainer;
  final Color onCompletedContainer;
  final Color highlight;
  final Color onHighlight;

  @override
  RitmoTokens copyWith({
    Color? completedContainer,
    Color? onCompletedContainer,
    Color? highlight,
    Color? onHighlight,
  }) {
    return RitmoTokens(
      completedContainer: completedContainer ?? this.completedContainer,
      onCompletedContainer: onCompletedContainer ?? this.onCompletedContainer,
      highlight: highlight ?? this.highlight,
      onHighlight: onHighlight ?? this.onHighlight,
    );
  }

  @override
  RitmoTokens lerp(covariant RitmoTokens? other, double t) {
    if (other == null) return this;

    return RitmoTokens(
      completedContainer: Color.lerp(
        completedContainer,
        other.completedContainer,
        t,
      )!,
      onCompletedContainer: Color.lerp(
        onCompletedContainer,
        other.onCompletedContainer,
        t,
      )!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      onHighlight: Color.lerp(onHighlight, other.onHighlight, t)!,
    );
  }
}
