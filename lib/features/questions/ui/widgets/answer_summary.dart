import 'package:material_ui/material_ui.dart';

import 'report_colors.dart';

class AnswerSummary extends StatelessWidget {
  const AnswerSummary({
    super.key,
    required this.wrong,
    required this.blank,
    this.guessed,
    this.guessedCorrect,
    this.annulled,
  });

  final int wrong, blank;
  final int? guessed, guessedCorrect, annulled;

  @override
  Widget build(BuildContext context) {
    final colors = ReportColors(context);
    final scheme = colors.scheme;
    final items = [
      (Icons.cancel_outlined, scheme.error, 'Erros: $wrong'),
      (Icons.crop_square, scheme.outline, 'Em branco: $blank'),
      if (guessed != null)
        (Icons.help_outline, colors.warning, 'Chutes: $guessed'),
      if (guessedCorrect != null)
        (
          Icons.check_circle_outline,
          colors.success,
          'Chutes certos: $guessedCorrect',
        ),
      if (annulled != null)
        (Icons.block, scheme.onSurfaceVariant, 'Anuladas: $annulled'),
    ];
    return Column(
      spacing: 8,
      children: [
        for (var i = 0; i < items.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                for (final (icon, color, label) in items.skip(i).take(2))
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 6,
                        children: [
                          Icon(icon, color: color, size: 22),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (i + 1 == items.length) const Spacer(),
              ],
            ),
          ),
      ],
    );
  }
}
