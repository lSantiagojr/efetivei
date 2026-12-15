import 'package:material_ui/material_ui.dart';

import 'exam_text.dart';

/// Enunciado de uma questão do banco (`payload`), sem alternativas nem
/// gabarito. Mostra a banca e o selo "autoral" quando a fonte indicar.
class QuestionView extends StatelessWidget {
  const QuestionView({super.key, required this.details});
  final Map<String, Object?> details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final source = details['source'] as String?;
    final authored = source == 'Autoral';
    final passage = details['passage'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (source != null)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (authored)
                Chip(
                  avatar: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Autoral'),
                  visualDensity: VisualDensity.compact,
                )
              else
                Text(
                  'Banca: $source',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        if (passage != null && passage.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(16),
            ),
            child: ExamText(passage, style: theme.textTheme.bodyMedium),
          ),
        ],
        const SizedBox(height: 12),
        ExamText(
          (details['prompt'] as String?) ?? '',
          style: theme.textTheme.titleMedium,
          figure: details['figure'] as String?,
        ),
      ],
    );
  }
}
