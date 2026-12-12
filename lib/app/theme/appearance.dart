import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Minimum contrast for text, including the label drawn on buttons (WCAG AA).
const double minimumTextContrast = 4.5;

/// Color families available for the theme, the buttons and the text.
enum AppearanceTone {
  ritmo(
    label: 'Índigo Ritmo',
    lightAccent: Color(0xFF5243D9),
    darkAccent: Color(0xFFBCB6FF),
    lightText: Color(0xFF191B39),
    darkText: Color(0xFFF6F5FF),
  ),
  ocean(
    label: 'Oceano',
    lightAccent: Color(0xFF0B6A93),
    darkAccent: Color(0xFF8DD3F5),
    lightText: Color(0xFF0F2A3A),
    darkText: Color(0xFFEFF8FD),
  ),
  forest(
    label: 'Floresta',
    lightAccent: Color(0xFF276E45),
    darkAccent: Color(0xFF8FD9AA),
    lightText: Color(0xFF15301F),
    darkText: Color(0xFFF0FAF3),
  ),
  terracotta(
    label: 'Terracota',
    lightAccent: Color(0xFFA6471B),
    darkAccent: Color(0xFFFFB68F),
    lightText: Color(0xFF3A1D10),
    darkText: Color(0xFFFFF4EE),
  ),
  berry(
    label: 'Amora',
    lightAccent: Color(0xFFA42B63),
    darkAccent: Color(0xFFFFB0CF),
    lightText: Color(0xFF3A1226),
    darkText: Color(0xFFFFF1F6),
  );

  const AppearanceTone({
    required this.label,
    required this.lightAccent,
    required this.darkAccent,
    required this.lightText,
    required this.darkText,
  });

  final String label;
  final Color lightAccent;
  final Color darkAccent;
  final Color lightText;
  final Color darkText;

  Color accent(bool dark) => dark ? darkAccent : lightAccent;
  Color text(bool dark) => dark ? darkText : lightText;

  static AppearanceTone parse(Object? name) => values.firstWhere(
    (tone) => tone.name == name,
    orElse: () => AppearanceTone.ritmo,
  );
}

/// Font families bundled with Android, so they work offline.
enum AppearanceFont {
  system(label: 'Sistema', family: null),
  serif(label: 'Serifada', family: 'serif'),
  monospace(label: 'Monoespaçada', family: 'monospace');

  const AppearanceFont({required this.label, required this.family});

  final String label;
  final String? family;

  static AppearanceFont parse(Object? name) => values.firstWhere(
    (font) => font.name == name,
    orElse: () => AppearanceFont.system,
  );
}

/// User-chosen look of the app. The default is Ritmo in light mode.
@immutable
final class Appearance {
  const Appearance({
    this.dark = false,
    this.tone = AppearanceTone.ritmo,
    this.button = AppearanceTone.ritmo,
    this.text = AppearanceTone.ritmo,
    this.font = AppearanceFont.system,
  });

  /// Reads stored data. Accepts null, invalid JSON and the legacy values
  /// `light` and `dark`; anything unknown falls back to the default.
  factory Appearance.decode(String? source) {
    final raw = source?.trim();
    if (raw == null || raw.isEmpty) return const Appearance();
    if (raw == 'dark') return const Appearance(dark: true);
    if (raw == 'light') return const Appearance();

    Object? data;
    try {
      data = jsonDecode(raw);
    } on FormatException {
      return const Appearance();
    }
    if (data is String) return Appearance.decode(data);
    if (data is! Map) return const Appearance();

    return Appearance(
      dark: data['dark'] == true,
      tone: AppearanceTone.parse(data['tone']),
      button: AppearanceTone.parse(data['button']),
      text: AppearanceTone.parse(data['text']),
      font: AppearanceFont.parse(data['font']),
    );
  }

  static const int version = 1;

  final bool dark;
  final AppearanceTone tone;
  final AppearanceTone button;
  final AppearanceTone text;
  final AppearanceFont font;

  String encode() => jsonEncode(<String, Object>{
    'v': version,
    'dark': dark,
    'tone': tone.name,
    'button': button.name,
    'text': text.name,
    'font': font.name,
  });

  Appearance copyWith({
    bool? dark,
    AppearanceTone? tone,
    AppearanceTone? button,
    AppearanceTone? text,
    AppearanceFont? font,
  }) {
    return Appearance(
      dark: dark ?? this.dark,
      tone: tone ?? this.tone,
      button: button ?? this.button,
      text: text ?? this.text,
      font: font ?? this.font,
    );
  }

  /// Applies a preset: theme, button and text share the same tone.
  Appearance withPreset(AppearanceTone preset) =>
      copyWith(tone: preset, button: preset, text: preset);

  bool get isDefault =>
      tone == AppearanceTone.ritmo &&
      button == AppearanceTone.ritmo &&
      text == AppearanceTone.ritmo &&
      font == AppearanceFont.system;

  /// Builds the theme for [dark] mode on top of [AppTheme.light] or
  /// [AppTheme.dark], which stay untouched for the default Ritmo look.
  ThemeData buildTheme(bool dark) {
    final base = dark ? AppTheme.dark : AppTheme.light;
    if (isDefault) return base;

    var colors = base.colorScheme;
    var ritmo = base.extension<RitmoTokens>()!;

    if (tone != AppearanceTone.ritmo) {
      final accent = tone.accent(dark);
      final ground = dark ? const Color(0xFF121317) : const Color(0xFFFFFFFF);
      final surface = Color.alphaBlend(
        accent.withValues(alpha: dark ? 0.06 : 0.04),
        ground,
      );
      final container = Color.alphaBlend(
        accent.withValues(alpha: dark ? 0.24 : 0.12),
        surface,
      );
      colors = colors.copyWith(
        surface: surface,
        surfaceContainerLow: dark
            ? Color.alphaBlend(accent.withValues(alpha: 0.1), ground)
            : ground,
        primaryContainer: container,
        onPrimaryContainer: ensureContrast(accent, container),
        outlineVariant: Color.alphaBlend(
          tone.text(dark).withValues(alpha: dark ? 0.2 : 0.12),
          surface,
        ),
      );
    }

    final buttonColors = safeButtonColors(button.accent(dark));
    final textColor = ensureContrast(
      ensureContrast(text.text(dark), colors.surface),
      colors.surfaceContainerLow,
    );
    final variant = ensureContrast(
      ensureContrast(
        Color.lerp(textColor, colors.surface, 0.32)!,
        colors.surface,
      ),
      colors.surfaceContainerLow,
    );
    colors = colors.copyWith(
      primary: buttonColors.fill,
      onPrimary: buttonColors.label,
      onSurface: textColor,
      onSurfaceVariant: variant,
      onPrimaryContainer: ensureContrast(
        colors.onPrimaryContainer,
        colors.primaryContainer,
      ),
    );

    if (button != AppearanceTone.ritmo) {
      final highlight = safeButtonColors(button.lightAccent);
      ritmo = ritmo.copyWith(
        highlight: highlight.fill,
        onHighlight: highlight.label,
      );
    }
    ritmo = ritmo.copyWith(
      onCompletedContainer: ensureContrast(
        ritmo.onCompletedContainer,
        ritmo.completedContainer,
      ),
    );

    final family = font.family;
    final textTheme = base.textTheme.apply(
      fontFamily: family,
      bodyColor: textColor,
      displayColor: textColor,
    );

    return base.copyWith(
      colorScheme: colors,
      scaffoldBackgroundColor: colors.surface,
      textTheme: textTheme,
      primaryTextTheme: base.primaryTextTheme.apply(fontFamily: family),
      dividerTheme: base.dividerTheme.copyWith(color: colors.outlineVariant),
      progressIndicatorTheme: base.progressIndicatorTheme.copyWith(
        color: colors.primary,
        linearTrackColor: colors.outlineVariant,
      ),
      extensions: <ThemeExtension<dynamic>>[ritmo],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Appearance &&
      other.dark == dark &&
      other.tone == tone &&
      other.button == button &&
      other.text == text &&
      other.font == font;

  @override
  int get hashCode => Object.hash(dark, tone, button, text, font);
}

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

/// Button fill and label with readable contrast. The label is white or a near
/// black ink, and the fill is adjusted when neither reaches the minimum.
({Color fill, Color label}) safeButtonColors(Color fill) {
  const white = Color(0xFFFFFFFF);
  const ink = Color(0xFF14152A);
  final label = contrastRatio(white, fill) >= contrastRatio(ink, fill)
      ? white
      : ink;
  return (fill: ensureContrast(fill, label), label: label);
}
