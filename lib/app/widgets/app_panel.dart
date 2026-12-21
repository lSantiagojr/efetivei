import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../layout/breakpoints.dart';
import 'press_feedback.dart';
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
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final desktopTap = isDesktop(context) && widget.onTap != null;
    if (!desktopTap) hovered = false;
    final colors = Theme.of(context).colorScheme;
    final border =
        widget.borderColor ??
        (widget.color == null ? colors.outlineVariant : null);
    final surface = PressFeedback(
      onPressed: widget.onTap,
      builder: (press) => Material(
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
          onTap: press,
          child: Padding(
            padding: widget.padding,
            child: SizedBox(width: double.infinity, child: widget.child),
          ),
        ),
      ),
    );
    return Padding(
      padding: widget.margin,
      child: desktopTap
          ? MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => hovered = true),
              onExit: (_) {
                if (hovered) setState(() => hovered = false);
              },
              child: AnimatedContainer(
                duration: Motion.of(context),
                curve: Motion.curve,
                transform: Matrix4.translationValues(0, hovered ? -2 : 0, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius),
                  boxShadow: hovered
                      ? [
                          BoxShadow(
                            color: colors.primary.withValues(alpha: .25),
                            blurRadius: 28,
                            spreadRadius: -10,
                            offset: const Offset(0, 14),
                          ),
                        ]
                      : null,
                ),
                child: surface,
              ),
            )
          : surface,
    );
  }
}
