import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';

export 'question_navigation_bar.dart';

enum QuestionMapState {
  answered('Respondida', Icons.check, StadiumBorder()),
  pending(
    'Escolhida, falta confirmar',
    Icons.pending_outlined,
    StadiumBorder(),
  ),
  reviewPending(
    'Marcada para revisar, escolhida, falta confirmar',
    Icons.flag_outlined,
    StadiumBorder(),
  ),
  reviewAnswered(
    'Marcada para revisar, respondida',
    Icons.flag_outlined,
    StadiumBorder(),
  ),
  skipped(
    'Pulada',
    Icons.redo,
    RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
  ),
  review(
    'Marcada para revisar',
    Icons.flag_outlined,
    RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
  ),
  unseen('Não vista', Icons.visibility_off_outlined, RoundedRectangleBorder()),
  current('Atual', Icons.place_outlined, CircleBorder()),
  blank('Em branco', Icons.crop_square, RoundedRectangleBorder()),
  guessed('Chute', Icons.help_outline, StadiumBorder()),
  annulled(
    'Anulada',
    Icons.block,
    BeveledRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
  );

  const QuestionMapState(this.label, this.icon, this.shape);
  final String label;
  final IconData icon;
  final OutlinedBorder shape;
}

class QuestionMap extends StatelessWidget {
  const QuestionMap({
    super.key,
    required this.states,
    required this.onSelect,
    this.currentIndex,
    this.legend = const [
      QuestionMapState.answered,
      QuestionMapState.skipped,
      QuestionMapState.review,
      QuestionMapState.unseen,
      QuestionMapState.current,
    ],
  });

  final List<QuestionMapState> states;
  final ValueChanged<int> onSelect;
  final int? currentIndex;
  final List<QuestionMapState> legend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = <QuestionMapState, int>{};
    for (final state in states) {
      void count(QuestionMapState category) =>
          counts.update(category, (count) => count + 1, ifAbsent: () => 1);
      switch (state) {
        case QuestionMapState.reviewPending:
          count(QuestionMapState.review);
          count(QuestionMapState.pending);
        case QuestionMapState.reviewAnswered:
          count(QuestionMapState.review);
          count(QuestionMapState.answered);
        default:
          count(state);
      }
    }
    if (currentIndex case final int index
        when index >= 0 && index < states.length) {
      if (states[index] != QuestionMapState.current) {
        counts.update(
          QuestionMapState.current,
          (n) => n + 1,
          ifAbsent: () => 1,
        );
      }
    }
    final numberStyle = theme.textTheme.labelLarge!;
    final numbers = TextPainter(
      text: TextSpan(text: '${states.length}', style: numberStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final tileWidth = max(48.0, numbers.width + 14);
    final tileHeight = max(48.0, numbers.height + 30);
    numbers.dispose();
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const inset = RitmoTokens.pageInset;
          const spacing = 8.0;
          final width = constraints.maxWidth - 2 * inset;
          final columns = max(
            1,
            ((width + spacing) / (tileWidth + spacing)).floor(),
          );
          return CustomScrollView(
            shrinkWrap: true,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(inset, inset, inset, 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Questões', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          for (final state in {...legend, ...counts.keys})
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(state.icon, size: 16),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '${state.label} · ${counts[state] ?? 0}',
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(inset, 0, inset, inset),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: tileHeight,
                    mainAxisSpacing: spacing,
                    crossAxisSpacing: spacing,
                  ),
                  itemCount: states.length,
                  itemBuilder: (context, index) =>
                      _tile(theme.colorScheme, index, states[index]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(ColorScheme colors, int index, QuestionMapState state) {
    final current = index == currentIndex || state == QuestionMapState.current;
    final (background, foreground) = switch (state) {
      QuestionMapState.answered => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      QuestionMapState.skipped => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      QuestionMapState.review ||
      QuestionMapState.reviewPending ||
      QuestionMapState.reviewAnswered ||
      QuestionMapState.guessed => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      QuestionMapState.current => (colors.primary, colors.onPrimary),
      _ => (colors.surfaceContainer, colors.onSurface),
    };
    void select() => onSelect(index);
    return Semantics(
      button: true,
      selected: current,
      label:
          'Questão ${index + 1}, ${state.label.toLowerCase()}'
          '${current && state != QuestionMapState.current ? ', atual' : ''}',
      excludeSemantics: true,
      onTap: select,
      child: OutlinedButton(
        onPressed: select,
        style: OutlinedButton.styleFrom(
          shape: state.shape,
          side: BorderSide(
            color: current ? colors.primary : colors.outline,
            width: current ? 3 : 1,
          ),
          backgroundColor: background,
          foregroundColor: foreground,
          visualDensity: VisualDensity.standard,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.all(6),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${index + 1}'),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(state.icon, size: 16),
                if (current && state != QuestionMapState.current)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      QuestionMapState.current.icon,
                      color: colors.primary,
                      size: 16,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
