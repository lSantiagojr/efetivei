import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

class PressFeedback extends StatefulWidget {
  const PressFeedback({
    super.key,
    required this.onPressed,
    required this.builder,
  });
  final VoidCallback? onPressed;
  final Widget Function(VoidCallback? press) builder;
  @override
  State<PressFeedback> createState() => _PressState();
}

class _PressState extends State<PressFeedback> {
  int taps = 0;
  bool down = false;
  void press() {
    if (Motion.of(context) != Duration.zero) {
      HapticFeedback.lightImpact();
      setState(() => taps++);
    }
    widget.onPressed?.call();
  }

  void touch(bool value) {
    if (mounted && down != value) setState(() => down = value);
  }

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.fast);
    return Listener(
      onPointerDown: (_) => touch(widget.onPressed != null),
      onPointerUp: (_) => touch(false),
      onPointerCancel: (_) => touch(false),
      child: AnimatedScale(
        duration: duration,
        scale: down && duration != Duration.zero ? 0.975 : 1,
        child: Stack(
          alignment: Alignment.bottomCenter,
          fit: StackFit.passthrough,
          children: [
            widget.builder(widget.onPressed == null ? null : press),
            if (taps > 0 && duration != Duration.zero)
              Positioned(
                left: 12,
                right: 12,
                bottom: 1,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(taps),
                    duration: Motion.of(context, Motion.slow),
                    tween: Tween(begin: 0, end: 1),
                    builder: (context, t, _) => Opacity(
                      opacity: 1 - t,
                      child: FractionallySizedBox(
                        widthFactor: Motion.curve.transform(t),
                        child: Container(
                          height: 4,
                          color: Theme.of(context).colorScheme.inversePrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
