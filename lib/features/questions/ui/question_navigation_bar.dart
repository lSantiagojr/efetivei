import 'package:material_ui/material_ui.dart';

class QuestionNavigationBar extends StatelessWidget {
  const QuestionNavigationBar({
    super.key,
    this.onPrevious,
    this.onNext,
    this.onSkip,
  });

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size(48, 48),
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    );
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: style,
            onPressed: onPrevious,
            child: const Text('Anterior', textAlign: TextAlign.center),
          ),
        ),
        if (onSkip != null) ...[
          const SizedBox(width: 4),
          Expanded(
            child: TextButton(
              style: style,
              onPressed: onSkip,
              child: const Text('Pular', textAlign: TextAlign.center),
            ),
          ),
        ],
        const SizedBox(width: 4),
        Expanded(
          child: OutlinedButton(
            style: style,
            onPressed: onNext,
            child: const Text('Próxima', textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }
}
