import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';

export 'question_navigation_bar.dart';

enum QuestionMapState {
  answered('Respondida', Icons.check, StadiumBorder()),
  incorrect('Errada', Icons.close, StadiumBorder()),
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
    this.desktop = false,
    this.subjects = const [],
    this.legend = const [
      QuestionMapState.answered,
      QuestionMapState.skipped,
      QuestionMapState.review,
      QuestionMapState.unseen,
      QuestionMapState.current,
    ],
  });

  final bool desktop;
  final List<String> subjects;
  final List<QuestionMapState> states;
  final ValueChanged<int> onSelect;
  final int? currentIndex;
  final List<QuestionMapState> legend;

  @override
  Widget build(BuildContext context) {
    if (desktop) return _DesktopMap(map: this);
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
        case QuestionMapState.incorrect:
          count(QuestionMapState.incorrect);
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
                      _tile(context, index, states[index]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, int index, QuestionMapState state) {
    final colors = Theme.of(context).colorScheme;
    final tokens = RitmoTokens.of(context);
    final current = index == currentIndex || state == QuestionMapState.current;
    final (background, foreground) = switch (state) {
      QuestionMapState.answered => (
        desktop ? tokens.completedContainer : colors.primaryContainer,
        desktop ? tokens.onCompletedContainer : colors.onPrimaryContainer,
      ),
      QuestionMapState.incorrect => (
        colors.errorContainer,
        colors.onErrorContainer,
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
    final tile = Semantics(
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
            color: desktop && state == QuestionMapState.unseen
                ? colors.surfaceContainer
                : current
                ? colors.primary
                : colors.outline,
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
                Icon(
                  desktop && state == QuestionMapState.unseen
                      ? Icons.radio_button_unchecked
                      : state.icon,
                  size: 16,
                ),
                if (desktop && state == QuestionMapState.reviewAnswered)
                  const Icon(Icons.check, size: 16),
                if (desktop && state == QuestionMapState.reviewPending)
                  const Icon(Icons.pending_outlined, size: 16),
                if (!desktop && current && state != QuestionMapState.current)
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
    final outlinedTile = desktop && state == QuestionMapState.unseen
        ? CustomPaint(
            foregroundPainter: _DashedOutline(colors.outline),
            child: tile,
          )
        : tile;
    if (!desktop || !current) return outlinedTile;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: state.shape.copyWith(side: BorderSide(color: colors.primary)),
      ),
      child: Padding(padding: const EdgeInsets.all(3), child: outlinedTile),
    );
  }
}

class _DesktopMap extends StatefulWidget {
  const _DesktopMap({required this.map});
  final QuestionMap map;

  @override
  State<_DesktopMap> createState() => _DesktopMapState();
}

class _DesktopMapState extends State<_DesktopMap> {
  QuestionMapState? _filter;

  bool _matches(QuestionMapState state, QuestionMapState? filter) =>
      filter == null ||
      state == filter ||
      (filter == QuestionMapState.review &&
          (state == QuestionMapState.reviewAnswered ||
              state == QuestionMapState.reviewPending)) ||
      (filter == QuestionMapState.answered &&
          (state == QuestionMapState.reviewAnswered ||
              state == QuestionMapState.incorrect)) ||
      (filter == QuestionMapState.pending &&
          state == QuestionMapState.reviewPending);

  String _filterLabel(QuestionMapState state) => switch (state) {
    QuestionMapState.pending => 'A confirmar',
    QuestionMapState.review => 'Revisar',
    _ => state.label,
  };

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    final states = map.states;
    final filters = {
      ...map.legend.where((state) => state != QuestionMapState.current),
      for (final state in states)
        if (state == QuestionMapState.reviewPending)
          QuestionMapState.pending
        else if (state == QuestionMapState.reviewAnswered)
          QuestionMapState.review
        else
          state,
    };
    final groups = <String, List<int>>{};
    for (var i = 0; i < states.length; i++) {
      if (_matches(states[i], _filter)) {
        groups
            .putIfAbsent(
              i < map.subjects.length ? map.subjects[i] : 'Questões',
              () => [],
            )
            .add(i);
      }
    }
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return ListView(
      // O cartão lateral já dá RitmoTokens.columnGap; completa até 16.
      padding: const EdgeInsets.all(16 - RitmoTokens.columnGap),
      children: [
        Text(
          'Questões',
          style: theme.textTheme.titleLarge?.copyWith(
            fontFamily: theme.textTheme.bodyLarge?.fontFamily,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: Text('Mostrar todas (${states.length})'),
              selected: _filter == null,
              onSelected: (_) => setState(() => _filter = null),
            ),
            for (final filter in filters)
              FilterChip(
                label: Text(
                  '${_filterLabel(filter)} (${states.where((s) => _matches(s, filter)).length})',
                ),
                selected: _filter == filter,
                onSelected: (_) =>
                    setState(() => _filter = _filter == filter ? null : filter),
              ),
          ],
        ),
        if (groups.isEmpty)
          TextButton(
            onPressed: () => setState(() => _filter = null),
            child: const Text('Mostrar todas'),
          ),
        for (final group in groups.entries) ...[
          const Divider(),
          Text(group.key, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in group.value)
                SizedBox(
                  width: max(58, 40 * scale),
                  height: max(60, 42 + 20 * scale),
                  child: map._tile(context, i, states[i]),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DashedOutline extends CustomPainter {
  const _DashedOutline(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          bounds.deflate(1),
          const Radius.circular(RitmoTokens.actionRadius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (var offset = 0.0; offset < metric.length; offset += 6) {
        canvas.drawPath(
          metric.extractPath(offset, min(offset + 3, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedOutline oldDelegate) =>
      oldDelegate.color != color;
}
