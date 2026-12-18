import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

/// Barra de progresso que desliza até o novo valor.
class SmoothProgress extends StatelessWidget {
  const SmoothProgress(this.value, {super.key, this.color, this.label});

  final double value;
  final Color? color;
  final String? label;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.clamp(0, 1)),
    duration: Motion.of(context, Motion.slow),
    curve: Motion.curve,
    builder: (_, shown, _) => LinearProgressIndicator(
      value: shown,
      color: color,
      semanticsLabel: label,
      semanticsValue: '${(value.clamp(0, 1) * 100).round()}%',
    ),
  );
}
