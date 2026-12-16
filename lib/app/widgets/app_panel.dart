import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/ritmo_tokens.dart';

/// Superfície padrão do app. Com [onTap], responde ao toque com a tinta do
/// Material e encolhe de leve.
class AppPanel extends StatefulWidget {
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
  State<AppPanel> createState() => _AppPanelState();
}

class _AppPanelState extends State<AppPanel> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border =
        widget.borderColor ??
        (widget.color == null ? colors.outlineVariant : null);
    return Padding(
      padding: widget.margin,
      child: AnimatedScale(
        scale: pressed ? .98 : 1,
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        child: Material(
          color: widget.color ?? colors.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          animationDuration: Motion.of(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.radius),
            side: border == null
                ? BorderSide.none
                : BorderSide(color: border, width: widget.borderWidth),
          ),
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: widget.onTap == null
                ? null
                : (value) => setState(() => pressed = value),
            child: Padding(
              padding: widget.padding,
              child: SizedBox(width: double.infinity, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}
