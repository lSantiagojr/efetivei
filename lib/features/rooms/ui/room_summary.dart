import 'package:material_ui/material_ui.dart';

import '../../friends/domain/social.dart';

class RoomSummary extends StatelessWidget {
  const RoomSummary(this.summary, {super.key});
  final Json summary;

  @override
  Widget build(BuildContext context) {
    final count = summary['question_count'] as int;
    final duration = switch (summary) {
      {'minutes': final int minutes} => '$minutes min para a prova toda',
      {'seconds': final int seconds} => '$seconds s por questão',
      _ => 'Sem relógio',
    };
    final subjects = <String, Set<String>>{};
    for (final pair in summary['content'] as List) {
      if (pair case [final String subject, final String topic]) {
        final topics = subjects.putIfAbsent(subject, () => {});
        if (topic.isNotEmpty) topics.add(topic);
      }
    }
    return Text(
      [
        '$count ${count == 1 ? 'questão' : 'questões'} · $duration',
        for (final MapEntry(:key, :value) in subjects.entries)
          value.isEmpty ? key : '$key · ${value.join(', ')}',
      ].join('\n'),
    );
  }
}
