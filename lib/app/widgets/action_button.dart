import 'package:material_ui/material_ui.dart';

import 'press_feedback.dart';

class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
    this.tonal = false,
    this.icon,
  });
  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  final ButtonStyle? style;
  final bool tonal;
  @override
  Widget build(BuildContext context) {
    final buttonStyle = (style ?? const ButtonStyle()).copyWith(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      visualDensity: VisualDensity.standard,
    );
    return PressFeedback(
      onPressed: onPressed,
      builder: (press) {
        if (icon != null) {
          return FilledButton.icon(
            style: buttonStyle,
            onPressed: press,
            icon: icon,
            label: child,
          );
        }
        return tonal
            ? FilledButton.tonal(
                style: buttonStyle,
                onPressed: press,
                child: child,
              )
            : FilledButton(style: buttonStyle, onPressed: press, child: child);
      },
    );
  }
}
