import 'package:material_ui/material_ui.dart';

import 'contrast.dart';
import 'ritmo_tokens.dart';

export 'ritmo_tokens.dart';

abstract final class AppTheme {
  // Aplicado aos navegadores da janela larga, incluindo páginas abertas pela raiz.
  static ThemeData desktop(ThemeData theme, {required bool reduceMotion}) {
    final colors = theme.colorScheme;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);
    ButtonStyle polish(ButtonStyle? original, {bool primary = false}) {
      final style = original ?? const ButtonStyle();
      return style.copyWith(
        animationDuration: duration,
        backgroundColor: primary
            ? style.backgroundColor
            : WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return style.backgroundColor?.resolve(states);
                }
                if (states.contains(WidgetState.hovered)) {
                  return Color.alphaBlend(
                    colors.primary.withValues(alpha: .16),
                    colors.surfaceContainerLow,
                  );
                }
                return style.backgroundColor?.resolve(states);
              }),
        overlayColor: primary
            ? WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.hovered) &&
                    !states.contains(WidgetState.pressed) &&
                    !states.contains(WidgetState.disabled)) {
                  return colors.onPrimary.withValues(alpha: .07);
                }
                return style.overlayColor?.resolve(states);
              })
            : style.overlayColor,
        side: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return BorderSide(
              color: primary ? colors.onPrimary : colors.primary,
              width: 3,
            );
          }
          if (!primary &&
              states.contains(WidgetState.hovered) &&
              !states.contains(WidgetState.disabled)) {
            return BorderSide(color: colors.primary.withValues(alpha: .4));
          }
          return style.side?.resolve(states);
        }),
        elevation: primary
            ? WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.hovered) &&
                    !states.contains(WidgetState.disabled)) {
                  return 4;
                }
                return style.elevation?.resolve(states);
              })
            : style.elevation,
        shadowColor: primary
            ? WidgetStatePropertyAll(colors.primary.withValues(alpha: .45))
            : style.shadowColor,
      );
    }

    return theme.copyWith(
      splashFactory: reduceMotion
          ? NoSplash.splashFactory
          : theme.splashFactory,
      filledButtonTheme: FilledButtonThemeData(
        style: polish(theme.filledButtonTheme.style, primary: true),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: polish(theme.outlinedButtonTheme.style),
      ),
      textButtonTheme: TextButtonThemeData(
        style: polish(theme.textButtonTheme.style),
      ),
    );
  }

  /// Texto corrido: desenhada para não confundir letras parecidas (I, l, 1).
  static const bodyFont = 'Atkinson Hyperlegible Next';

  /// Títulos.
  static const displayFont = 'Bricolage Grotesque';

  /// Mutirão.
  static final ThemeData light = build(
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
    RitmoTokens.light,
  );

  /// Madrugada.
  static final ThemeData dark = build(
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
    RitmoTokens.dark,
  );

  static ThemeData build(
    ColorScheme base,
    RitmoTokens ritmo, {
    String body = bodyFont,
    String display = displayFont,
  }) {
    Color layer(double alpha) => Color.alphaBlend(
      base.onSurface.withValues(alpha: alpha),
      base.surfaceContainerLow,
    );
    // Deriva os papéis que o Material usa em botões tonais, chips e diálogos,
    // para nenhum deles sair da família de cor escolhida.
    final colors = base.copyWith(
      secondary: base.primary,
      onSecondary: base.onPrimary,
      secondaryContainer: base.primaryContainer,
      onSecondaryContainer: base.onPrimaryContainer,
      surfaceContainerLowest: base.surfaceContainerLow,
      surfaceContainer: layer(.02),
      surfaceContainerHigh: layer(.04),
      surfaceContainerHighest: layer(.09),
      outline: ensureContrast(
        ensureContrast(
          Color.lerp(base.outlineVariant, base.onSurfaceVariant, .55)!,
          base.surfaceContainerLow,
          minimum: 3,
        ),
        base.surface,
        minimum: 3,
      ),
      surfaceTint: base.primary,
    );
    final text = _text(
      ThemeData(colorScheme: colors, fontFamily: body).textTheme,
      display,
    );

    const tapSize = Size(RitmoTokens.minimumTapSize, RitmoTokens.actionHeight);
    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
    );
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      colorScheme: colors,
      fontFamily: body,
      textTheme: text,
      scaffoldBackgroundColor: colors.surface,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      extensions: <ThemeExtension<dynamic>>[ritmo],
      dividerTheme: DividerThemeData(color: colors.outlineVariant),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(color: colors.onSurface),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: tapSize,
          shape: actionShape,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: tapSize,
          shape: actionShape,
          side: BorderSide(color: colors.outline),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size.square(RitmoTokens.minimumTapSize),
          shape: actionShape,
          textStyle: text.labelLarge,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceContainerLow,
        selectedColor: colors.primaryContainer,
        side: BorderSide(color: colors.outlineVariant),
        shape: const StadiumBorder(),
        labelStyle: text.labelMedium?.copyWith(color: colors.onSurface),
        secondaryLabelStyle: text.labelMedium?.copyWith(
          color: colors.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        enabledBorder: field(colors.outline),
        focusedBorder: field(colors.primary, 2),
        errorBorder: field(colors.error),
        focusedErrorBorder: field(colors.error, 2),
      ),
      cardTheme: CardThemeData(
        color: colors.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RitmoTokens.panelRadius),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RitmoTokens.highlightRadius),
        ),
        titleTextStyle: text.titleLarge?.copyWith(color: colors.onSurface),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainerLow,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(RitmoTokens.heroRadius),
          ),
        ),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: colors.surfaceContainerLow),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: actionShape,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: colors.surfaceContainerLow,
        indicatorColor: colors.primaryContainer,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelMedium?.copyWith(
            color: states.contains(WidgetState.selected)
                ? colors.onSurface
                : colors.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.surfaceContainerHighest,
        linearMinHeight: RitmoTokens.progressHeight,
        borderRadius: BorderRadius.circular(RitmoTokens.progressHeight),
      ),
    );
  }

  static TextTheme _text(TextTheme t, String display) {
    TextStyle? title(TextStyle? style, double size, double height) =>
        style?.copyWith(
          fontFamily: display,
          fontSize: size,
          height: height,
          fontWeight: FontWeight.w700,
          letterSpacing: -.2,
        );
    TextStyle? body(
      TextStyle? style,
      double size,
      double height, [
      FontWeight weight = FontWeight.w400,
    ]) => style?.copyWith(
      fontSize: size,
      height: height,
      fontWeight: weight,
      letterSpacing: 0,
    );
    return t.copyWith(
      headlineMedium: title(t.headlineMedium, 34, 1.1),
      headlineSmall: title(t.headlineSmall, 28, 1.15),
      titleLarge: title(t.titleLarge, 21, 1.25),
      titleMedium: body(t.titleMedium, 17, 1.4, FontWeight.w700),
      titleSmall: body(t.titleSmall, 15, 1.35, FontWeight.w700),
      bodyLarge: body(t.bodyLarge, 16, 1.5),
      bodyMedium: body(t.bodyMedium, 15, 1.45),
      bodySmall: body(t.bodySmall, 13, 1.4),
      labelLarge: body(t.labelLarge, 15, 1.3, FontWeight.w700),
      labelMedium: body(t.labelMedium, 13, 1.3, FontWeight.w600),
      labelSmall: body(t.labelSmall, 12, 1.3, FontWeight.w600),
    );
  }
}
