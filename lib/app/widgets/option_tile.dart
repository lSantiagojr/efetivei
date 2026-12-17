import 'press_feedback.dart';

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/ritmo_tokens.dart';

enum OptionState { neutral, selected, correct, incorrect }

class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.leading,
    required this.child,
    required this.onTap,
    this.state = OptionState.neutral,
  });

  final Widget leading;
  final Widget child;
  final VoidCallback? onTap;
  final OptionState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tokens = RitmoTokens.of(context);
    final (background, foreground, border, indicator) = switch (state) {
      OptionState.neutral => (
        colors.surfaceContainerLow,
        colors.onSurface,
        colors.outlineVariant,
        null,
      ),
      OptionState.selected => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
        colors.primary,
        Icons.radio_button_checked,
      ),
      OptionState.correct => (
        tokens.completedContainer,
        tokens.onCompletedContainer,
        tokens.onCompletedContainer,
        Icons.check,
      ),
      OptionState.incorrect => (
        colors.errorContainer,
        colors.onErrorContainer,
        colors.onErrorContainer,
        Icons.close,
      ),
    };
    const radius = BorderRadius.all(Radius.circular(RitmoTokens.optionRadius));
    final duration = Motion.of(context);
    return Semantics(
      selected: state == OptionState.selected,
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.curve,
        decoration: BoxDecoration(color: background, borderRadius: radius),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: border,
            width: state == OptionState.selected ? 2 : 1,
          ),
        ),
        child: PressFeedback(
          onPressed: onTap,
          builder: (press) => OutlinedButton(
            onPressed: press,
            style: ButtonStyle(
              animationDuration: duration,
              visualDensity: VisualDensity.standard,
              minimumSize: const WidgetStatePropertyAll(
                Size(0, RitmoTokens.minimumTapSize),
              ),
              padding: const WidgetStatePropertyAll(EdgeInsets.all(12)),
              shape: const WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: radius),
              ),
              side: const WidgetStatePropertyAll(BorderSide.none),
              foregroundColor: WidgetStatePropertyAll(foreground),
              iconColor: WidgetStatePropertyAll(foreground),
              iconSize: const WidgetStatePropertyAll(20),
              textStyle: WidgetStatePropertyAll(theme.textTheme.bodyMedium),
            ),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(child: child),
                if (indicator != null) ...[
                  const SizedBox(width: 8),
                  Icon(
                    indicator,
                    semanticLabel: switch (state) {
                      OptionState.correct => 'Resposta correta',
                      OptionState.incorrect => 'Resposta incorreta',
                      _ => null,
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
