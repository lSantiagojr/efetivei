import 'package:material_ui/material_ui.dart';

/// Durações e curvas das animações. Com "remover animações" ligado no
/// aparelho, [of] devolve zero e a mudança é imediata.
abstract final class Motion {
  static const celebration = Duration(milliseconds: 1800);
  static const step = Duration(milliseconds: 180);
  static const fast = Duration(milliseconds: 120);
  static const normal = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 600);
  static const curve = Curves.easeOutCubic;
  static const spring = Cubic(.34, 1.56, .64, 1);
  static const theme = Duration(milliseconds: 320);

  static Duration of(BuildContext context, [Duration duration = normal]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}
