import 'package:material_ui/material_ui.dart';

class GuessChip extends StatelessWidget {
  const GuessChip({super.key, required this.value, required this.onToggle});

  final bool value;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: MergeSemantics(
        child: Material(
          color: value
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeFocus(
                    child: Checkbox(
                      value: value,
                      onChanged: onToggle == null ? null : (_) => onToggle!(),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      'Chutei',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: onToggle == null
                            ? colors.onSurfaceVariant
                            : value
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 18),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
