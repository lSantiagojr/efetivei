import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/count_up.dart';
import '../../../app/widgets/rise_in.dart';
import '../domain/report.dart';
import '../../friends/domain/social.dart';
import 'avatar.dart';

class Podium extends StatelessWidget {
  const Podium(this.report, {super.key});
  final RoomReport report;
  @override
  Widget build(BuildContext context) {
    final look = RitmoTokens.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final people = report.podium;
    final highest = people.isEmpty ? 0 : people.last['rank'] as int;
    Widget place(Json p) {
      final rank = p['rank'] as int;
      final order = highest - rank;
      final (bg, fg, medal) = switch (rank) {
        1 => (colors.tertiaryContainer, colors.onTertiaryContainer, 'Ouro'),
        2 => (colors.surfaceContainerHighest, colors.onSurface, 'Prata'),
        _ => (colors.secondaryContainer, colors.onSecondaryContainer, 'Bronze'),
      };
      return RiseIn(
        order: order,
        distance: 110,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RiseIn(
              order: order + 1,
              child: RoomAvatar(p, radius: rank == 1 ? 32 : 24),
            ),
            Text(
              displayName(p),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: look.onHighlight,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(4, 10, 4, 12 + (3 - rank) * 22.0),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
              ),
              child: DefaultTextStyle(
                style: theme.textTheme.titleSmall!.copyWith(color: fg),
                child: Column(
                  children: [
                    RiseIn(
                      order: order + 2,
                      child: Icon(
                        Icons.workspace_premium,
                        color: fg,
                        semanticLabel: medal,
                      ),
                    ),
                    Text(
                      '$rankº',
                      style: theme.textTheme.titleLarge?.copyWith(color: fg),
                    ),
                    CountUp(
                      p['correct'],
                      order: order + 1,
                      suffix: ' de ${report.questions.length}',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(RitmoTokens.highlightRadius),
      child: ColoredBox(
        color: look.highlight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
          child: Column(
            children: [
              Semantics(
                header: true,
                child: Text(
                  report.message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: look.onHighlight,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              LayoutBuilder(
                builder: (c, box) {
                  if (people.length > 3 ||
                      box.maxWidth <
                          people.length *
                              MediaQuery.textScalerOf(c).scale(84)) {
                    return Column(
                      spacing: 12,
                      children: [for (final p in people) place(p)],
                    );
                  }
                  final lineup = people.length == 3 && people[1]['rank'] == 2
                      ? [people[1], people.first, people.last]
                      : people;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 6,
                    children: [
                      for (final p in lineup) Expanded(child: place(p)),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
