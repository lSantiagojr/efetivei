import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import 'press_feedback.dart';
import '../theme/ritmo_tokens.dart';

/// Superfície padrão do app. Com [onTap], responde ao toque com a tinta do
/// Material e encolhe de leve.
class AppPanel extends StatelessWidget {
  const AppPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.only(bottom: 14),
    this.radius = RitmoTokens.panelRadius,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final double radius;

  /// Sem cor, usa a superfície com contorno. Com cor, o preenchimento já
  /// separa o painel do fundo e o contorno só aparece com [borderColor].
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border =
        borderColor ?? (color == null ? colors.outlineVariant : null);
    return Padding(
      padding: margin,
      child: PressFeedback(
        onPressed: onTap,
        builder: (press) => Material(
          color: color ?? colors.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          animationDuration: Motion.of(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: border == null
                ? BorderSide.none
                : BorderSide(color: border, width: borderWidth),
          ),
          child: InkWell(
            onTap: press,
            child: Padding(
              padding: padding,
              child: SizedBox(width: double.infinity, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
