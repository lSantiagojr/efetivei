import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/count_up.dart';
import '../../../app/widgets/rise_in.dart';
import '../../../app/widgets/confetti.dart';
import '../../../app/theme/motion.dart';

class RoundEnding extends StatelessWidget {
  const RoundEnding({
    super.key,
    required this.correct,
    required this.total,
    this.firstName,
    this.avatar,
    this.goalReached,
    this.fresh = true,
  });

  final bool? goalReached;
  final bool fresh;
  final int correct;
  final int total;
  final String? firstName;
  final ImageProvider? avatar;

  @override
  Widget build(BuildContext context) {
    final perfect = total > 0 && correct == total;
    final earned = total > 0 && correct > 0 && (goalReached ?? perfect);
    final prefix = firstName == null ? '' : '$firstName, ';
    final message = total == 0
        ? 'Não há questões válidas para comparar.'
        : perfect
        ? 'Você acertou todas! Que tal mudar de assunto?'
        : earned
        ? 'Você atingiu o mínimo exigido. Vamos revisar o que ficou em dúvida?'
        : correct == 0
        ? 'Vamos por partes? Comece pela primeira questão e confira o comentário.'
        : correct * 2 >= total
        ? 'Você acertou pelo menos metade. Que tal revisar as que faltaram?'
        : 'Que tal voltar às dúvidas e tentar de novo?';
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        RiseIn(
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
                  if (earned)
                    RiseIn(
                      order: 2,
                      child: Icon(
                        Icons.workspace_premium,
                        semanticLabel: perfect
                            ? 'Medalha por acertar todas'
                            : 'Medalha pela meta atingida',
                        color: colors.primary,
                        size: 36,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              DefaultTextStyle(
                style: Theme.of(context).textTheme.headlineSmall!,
                child: CountUp(correct, suffix: ' de $total acertos', order: 1),
              ),
              const SizedBox(height: 6),
              Text(
                prefix.isEmpty
                    ? message
                    : '$prefix${message[0].toLowerCase()}${message.substring(1)}',
              ),
            ],
          ),
        ),
        if (earned && fresh && Motion.of(context) != Duration.zero)
          const Positioned.fill(child: Confetti()),
      ],
    );
  }
}
