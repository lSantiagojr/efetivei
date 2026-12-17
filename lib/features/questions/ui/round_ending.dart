import 'package:material_ui/material_ui.dart';

import '../../../app/theme/motion.dart';

class RoundEnding extends StatelessWidget {
  const RoundEnding({
    super.key,
    required this.correct,
    required this.total,
    this.firstName,
    this.avatar,
  });

  final int correct;
  final int total;
  final String? firstName;
  final ImageProvider? avatar;

  @override
  Widget build(BuildContext context) {
    final perfect = correct == total;
    final message = switch ((firstName, perfect)) {
      (final String name, true) => '$name, você acertou todas desta rodada!',
      (final String name, false) => '$name, confira onde vale praticar mais.',
      (null, true) => 'Você acertou todas desta rodada!',
      (null, false) => 'Confira onde vale praticar mais.',
    };
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.fast),
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CircleAvatar(
                foregroundImage: avatar,
                child: const Icon(Icons.person_outline),
              ),
              if (perfect)
                Icon(
                  Icons.emoji_events_outlined,
                  semanticLabel: 'Medalha por acertar todas',
                  color: Theme.of(context).colorScheme.primary,
                ),
            ],
          ),
          Text(
            '$correct de $total acertos',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(message),
        ],
      ),
    );
  }
}
