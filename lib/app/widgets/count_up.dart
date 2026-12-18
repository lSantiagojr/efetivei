import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, this.suffix = '', this.order = 0});
  final int value, order;
  final String suffix;
  @override
  Widget build(BuildContext context) {
    final total = Motion.slow + Motion.step * order;
    final duration = Motion.of(context, total);
    final label = '$value$suffix';
    if (duration == Duration.zero) return Text(label);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: duration,
        curve: Interval(
          1 - Motion.slow.inMilliseconds / total.inMilliseconds,
          1,
          curve: Motion.curve,
        ),
        builder: (_, v, _) => Text('${v.round()}$suffix'),
      ),
    );
  }
}
