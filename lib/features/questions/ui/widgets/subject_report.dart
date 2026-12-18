import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/smooth_progress.dart';
import '../../domain/question_round.dart';
import '../../domain/subject_performance.dart';
import 'report_colors.dart';

class SubjectReport extends StatelessWidget {
  const SubjectReport(this.scores, {super.key, this.details = const {}});

  final List<SubjectScore> scores;
  final Map<SubjectScore, String> details;

  String _message(SubjectScore low, SubjectScore high) {
    if (low.performance == Performance.strong) {
      return 'Mandou bem em ${high.label}! Que tal manter o ritmo?';
    }
    final next = 'Bora revisar ${low.label}?';
    if (high.accuracy == low.accuracy) return next;
    if (high.performance == Performance.strong) {
      return 'Mandou bem em ${high.label}! $next';
    }
    return 'Seu melhor resultado foi em ${high.label}. $next';
  }

  @override
  Widget build(BuildContext context) {
    final valid = scores.where((s) => s.total > 0).toList()
      ..sort((a, b) {
        final order = a.accuracy.compareTo(b.accuracy);
        return order == 0 ? a.label.compareTo(b.label) : order;
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (valid.isNotEmpty)
          Text(
            _message(valid.first, valid.last),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        for (final score in valid) _SubjectRow(score, details[score]),
        for (final score in scores.where((s) => s.total == 0))
          Text('${score.label} · Sem questões válidas'),
      ],
    );
  }
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow(this.score, this.detail);
  final SubjectScore score;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = ReportColors(context);
    final (color, icon, state) = switch (score.performance) {
      Performance.strong => (
        colors.success,
        Icons.check_circle_outline,
        'Bom desempenho',
      ),
      Performance.attention => (
        colors.warning,
        Icons.warning_amber_rounded,
        'Atenção',
      ),
      Performance.review => (
        colors.scheme.error,
        Icons.cancel_outlined,
        'Revisar',
      ),
    };
    final label = score.label;
    final name = Text(
      '$label · ${score.correct} de ${score.total}',
      style: text.titleSmall,
    );
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Text('${(100 * score.accuracy).round()}%', style: text.titleSmall),
        Icon(icon, color: color, size: 22, semanticLabel: state),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final size = MediaQuery.textScalerOf(context)
                  .scale(text.titleSmall?.fontSize ?? 14);
              if (box.maxWidth < size * 14) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    name,
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: status,
                    ),
                  ],
                );
              }
              return Row(
                spacing: 8,
                children: [
                  Expanded(child: name),
                  status,
                ],
              );
            },
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 5,
              child: SmoothProgress(score.accuracy, color: color, label: label),
            ),
          ),
          if (detail != null && detail!.isNotEmpty)
            Text(detail!, style: text.bodySmall),
        ],
      ),
    );
  }
}
