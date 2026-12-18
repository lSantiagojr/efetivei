import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/contrast.dart';
import '../../../../app/theme/ritmo_tokens.dart';

class ReportColors {
  ReportColors(BuildContext context)
    : scheme = Theme.of(context).colorScheme,
      success = RitmoTokens.of(context).onCompletedContainer;

  final ColorScheme scheme;
  final Color success;

  // O esquema não tem papel de alerta. Mantemos a intensidade do erro do tema.
  Color get warning => ensureContrast(
    HSLColor.fromColor(scheme.error).withHue(42).toColor(),
    scheme.surfaceContainerLow,
    minimum: 3.5,
  );
}
