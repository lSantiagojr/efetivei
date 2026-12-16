import 'package:material_ui/material_ui.dart';

@immutable
final class RitmoTokens extends ThemeExtension<RitmoTokens> {
  const RitmoTokens({
    required this.completedContainer,
    required this.onCompletedContainer,
    required this.highlight,
    required this.onHighlight,
  });

  static const light = RitmoTokens(
    onCompletedContainer: Color(0xFF147459),
    completedContainer: Color(0xFFE2F8EC),
    highlight: Color(0xFF4436BD),
    onHighlight: Color(0xFFFFFFFF),
  );
  static const dark = RitmoTokens(
    onCompletedContainer: Color(0xFF76E5B8),
    completedContainer: Color(0xFF143F39),
    highlight: Color(0xFF4436BD),
    onHighlight: Color(0xFFFFFFFF),
  );

  /// Tokens do tema atual; sem a extensão, os do modo claro ou escuro.
  static RitmoTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<RitmoTokens>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  static const double spacingUnit = 4;
  static const double columnGap = 12;
  static const double sectionGap = 16;
  static const double pageInset = 20;
  static const double minimumTapSize = 48;
  static const double actionHeight = 52;
  static const double actionRadius = 14;
  static const double optionRadius = 16;
  static const double highlightRadius = 24;
  static const double progressHeight = 8;

  /// Do mais discreto ao mais marcante: opção, painel, destaque e capa.
  static const double panelRadius = 20;
  static const double heroRadius = 28;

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
