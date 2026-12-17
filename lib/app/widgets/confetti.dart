import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

class Confetti extends StatelessWidget {
  const Confetti({super.key});
  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.celebration);
    if (duration == Duration.zero) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          duration: duration,
          tween: Tween(begin: 0, end: 1),
          builder: (_, t, _) => t == 1
              ? const SizedBox.shrink()
              : CustomPaint(
                  size: Size.infinite,
                  painter: _Rain(t, [
                    colors.primaryContainer,
                    colors.tertiary,
                    colors.secondaryContainer,
                    colors.inversePrimary,
                  ]),
                ),
        ),
      ),
    );
  }
}

class _Rain extends CustomPainter {
  _Rain(this.t, this.colors);
  final double t;
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint();
    for (var i = 0; i < 68; i++) {
      final y = t * 1.65 - (i * 17 % 59) / 100;
      if (y < 0 || y > 1) continue;
      canvas.save();
      canvas.translate(
        size.width * ((i * 37 % 71) / 71 + .09 * t * (i.isEven ? 1 : -1)),
        size.height * y,
      );
      canvas.rotate(i + t * 9);
      canvas.drawRect(
        const Rect.fromLTWH(-3, -6, 6, 12),
        brush..color = colors[i % colors.length],
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Rain old) => old.t != t || old.colors != colors;
}
