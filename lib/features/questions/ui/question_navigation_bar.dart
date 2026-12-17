import 'package:material_ui/material_ui.dart';

class QuestionNavigationBar extends StatelessWidget {
  const QuestionNavigationBar({
    super.key,
    this.onPrevious,
    this.onNext,
    this.nextLabel = 'Próxima',
  });

  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final String nextLabel;

  @override
  Widget build(BuildContext context) {
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size(48, 48),
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: OutlinedButton(
              style: style,
              onPressed: onPrevious,
              child: const Text('Anterior', textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              style: style,
              onPressed: onNext,
              child: Text(nextLabel, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}
