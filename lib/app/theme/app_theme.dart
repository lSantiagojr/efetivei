import 'package:material_ui/material_ui.dart';

import 'ritmo_tokens.dart';

export 'ritmo_tokens.dart';

abstract final class AppTheme {
  /// Mutirão.
  static final ThemeData light = _build(
    ColorScheme.fromSeed(seedColor: const Color(0xFF5243D9)).copyWith(
      primary: const Color(0xFF5243D9),
      onPrimary: const Color(0xFFFFFFFF),
      primaryContainer: const Color(0xFFEBE9FF),
      onPrimaryContainer: const Color(0xFF5243D9),
      surface: const Color(0xFFF7F8FF),
      surfaceContainerLow: const Color(0xFFFFFFFF),
      onSurface: const Color(0xFF191B39),
      onSurfaceVariant: const Color(0xFF616583),
      outlineVariant: const Color(0xFFE2E4F3),
    ),
    const RitmoTokens(
      onCompletedContainer: Color(0xFF147459),
      completedContainer: Color(0xFFE2F8EC),
      highlight: Color(0xFF4436BD),
      onHighlight: Color(0xFFFFFFFF),
    ),
  );

  /// Madrugada.
  static final ThemeData dark = _build(
    ColorScheme.fromSeed(
      seedColor: const Color(0xFF5243D9),
      brightness: Brightness.dark,
    ).copyWith(
      primary: const Color(0xFFBCB6FF),
      onPrimary: const Color(0xFF201C4C),
      primaryContainer: const Color(0xFF312D5C),
      onPrimaryContainer: const Color(0xFFBCB6FF),
      surface: const Color(0xFF14152A),
      surfaceContainerLow: const Color(0xFF20223D),
      onSurface: const Color(0xFFF6F5FF),
      onSurfaceVariant: const Color(0xFFB8BADA),
      outlineVariant: const Color(0xFF373957),
    ),
    const RitmoTokens(
      onCompletedContainer: Color(0xFF76E5B8),
      completedContainer: Color(0xFF143F39),
      highlight: Color(0xFF4436BD),
      onHighlight: Color(0xFFFFFFFF),
    ),
  );

  static ThemeData _build(ColorScheme colors, RitmoTokens ritmo) {
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      extensions: <ThemeExtension<dynamic>>[ritmo],
      dividerTheme: DividerThemeData(color: colors.outlineVariant),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(
            RitmoTokens.minimumTapSize,
            RitmoTokens.actionHeight,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.outlineVariant,
        linearMinHeight: RitmoTokens.progressHeight,
      ),
    );

    final text = theme.textTheme;
    return theme.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(
          fontSize: 26,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: text.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: text.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        bodyMedium: text.bodyMedium?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        labelLarge: text.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        bodySmall: text.bodySmall?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
