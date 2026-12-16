import 'package:material_ui/material_ui.dart';

import '../theme/illustrations.dart';
import '../theme/motion.dart';

/// Ícone em um quadrado arredondado. O fundo é opaco, para poder ficar sobre
/// a linha da trilha. [solid] preenche com a cor cheia.
class IconBadge extends StatelessWidget {
  const IconBadge(
    this.icon, {
    super.key,
    required this.color,
    this.solid = false,
    this.size = 44,
  });

  final IconData icon;
  final Color color;
  final bool solid;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: Motion.of(context),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: solid ? color : Illustration.tint(colors, color),
        borderRadius: BorderRadius.circular(size * .32),
      ),
      child: Icon(
        icon,
        size: size * .52,
        color: solid ? colors.surfaceContainerLow : color,
      ),
    );
  }
}
