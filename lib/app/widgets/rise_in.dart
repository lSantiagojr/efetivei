import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

class RiseIn extends StatelessWidget {
  const RiseIn({
    super.key,
    required this.child,
    this.order = 0,
    this.distance = 24,
  });
  final Widget child;
  final int order;
  final double distance;
  @override
  Widget build(BuildContext context) {
    final delay = Motion.step * order;
    final total = delay + Motion.slow;
    final duration = Motion.of(context, total);
    if (duration == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Interval(
        delay.inMilliseconds / total.inMilliseconds,
        1,
        curve: Motion.curve,
      ),
      child: child,
      builder: (_, v, c) => Transform.translate(
        offset: Offset(0, distance * (1 - v)),
        child: Opacity(opacity: v, child: c),
      ),
    );
  }
}
