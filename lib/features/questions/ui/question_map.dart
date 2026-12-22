import 'dart:math';

import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/theme/motion.dart';
import '../../../app/widgets/press_feedback.dart';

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
    this.marked = const [],
    this.guessed = const [],
    this.annotated = const [],
    this.revealErrors = false,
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
  final List<bool> marked, guessed, annotated;
  final bool revealErrors;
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
    final current = index == currentIndex || state == QuestionMapState.current;
    final (background, foreground) = switch (state) {
      QuestionMapState.answered => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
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
    return tile;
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
  int? _hovered, _focused;
  final _scroll = ScrollController();
  final _current = GlobalKey();

  QuestionMap get map => widget.map;

  bool _flag(List<bool> flags, int i) => i < flags.length && flags[i];

  bool _marked(int i) =>
      _flag(map.marked, i) ||
      const [
        QuestionMapState.review,
        QuestionMapState.reviewAnswered,
        QuestionMapState.reviewPending,
      ].contains(map.states[i]);

  bool _guessed(int i) =>
      _flag(map.guessed, i) || map.states[i] == QuestionMapState.guessed;

  QuestionMapState _state(int i) {
    final state = map.states[i];
    return switch (state) {
      QuestionMapState.reviewAnswered ||
      QuestionMapState.guessed => QuestionMapState.answered,
      QuestionMapState.reviewPending => QuestionMapState.pending,
      QuestionMapState.review =>
        i == map.currentIndex
            ? QuestionMapState.current
            : QuestionMapState.skipped,
      QuestionMapState.unseen when i == map.currentIndex =>
        QuestionMapState.current,
      _ => state,
    };
  }

  bool _matches(int i, QuestionMapState? filter) =>
      filter == null ||
      (filter == QuestionMapState.review && _marked(i)) ||
      (filter == QuestionMapState.guessed && _guessed(i)) ||
      (filter == QuestionMapState.answered &&
          _state(i) == QuestionMapState.incorrect) ||
      _state(i) == filter;

  String _label(QuestionMapState state) => switch (state) {
    QuestionMapState.pending => 'A confirmar',
    QuestionMapState.review => 'Revisar',
    _ => state.label,
  };

  IconData _icon(QuestionMapState state) => switch (state) {
    QuestionMapState.current => Icons.arrow_forward,
    QuestionMapState.unseen => Icons.radio_button_unchecked,
    QuestionMapState.pending => Icons.schedule,
    _ => state.icon,
  };

  String _subject(int i) =>
      i < map.subjects.length ? map.subjects[i] : 'Questões';

  String _description(int i) => [
    _state(i).label,
    if (i == map.currentIndex && _state(i) != QuestionMapState.current) 'Atual',
    if (_marked(i)) 'Revisar',
    if (_guessed(i)) 'Chute',
    if (_flag(map.annotated, i)) 'Anotação',
  ].join(' · ');

  void _revealCurrent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _filter != null || !_scroll.hasClients) return;
      final box = _current.currentContext?.findRenderObject();
      if (box == null || !box.attached) return;
      final viewport = RenderAbstractViewport.of(box);
      final top = viewport.getOffsetToReveal(box, 0).offset;
      final bottom = viewport.getOffsetToReveal(box, 1).offset;
      final position = _scroll.position;
      if (top < position.pixels) {
        position.jumpTo(
          top.clamp(position.minScrollExtent, position.maxScrollExtent),
        );
      } else if (bottom > position.pixels) {
        position.jumpTo(
          bottom.clamp(position.minScrollExtent, position.maxScrollExtent),
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _revealCurrent();
  }

  @override
  void didUpdateWidget(covariant _DesktopMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.map.currentIndex != map.currentIndex) {
      _hovered = _focused = null;
      _revealCurrent();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final body = theme.textTheme.bodyLarge!;
    final cellHeight = max(
      58.0,
      MediaQuery.textScalerOf(context).scale(body.fontSize!) *
              (body.height ?? 1) +
          34,
    );
    final indices = List.generate(map.states.length, (i) => i);
    final filters = {
      ...map.legend.where((s) => s != QuestionMapState.current),
      for (final i in indices)
        if (_state(i) != QuestionMapState.current) _state(i),
      QuestionMapState.pending,
      if (map.revealErrors) QuestionMapState.incorrect,
      if (map.guessed.isNotEmpty) QuestionMapState.guessed,
      if (map.marked.isNotEmpty || indices.any(_marked))
        QuestionMapState.review,
      ?_filter,
    };
    final visible = indices.where((i) => _matches(i, _filter)).toList();
    final inspected = _hovered ?? _focused ?? map.currentIndex;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Questões',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFamily: theme.textTheme.bodyLarge?.fontFamily,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Semantics(
                label: 'Filtrar por estado',
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(
                      RitmoTokens.actionRadius,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<QuestionMapState>(
                        isExpanded: true,
                        value: _filter ?? QuestionMapState.current,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onPrimaryContainer,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: QuestionMapState.current,
                            child: Text(
                              'Mostrar todas (${indices.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final filter in filters)
                            DropdownMenuItem(
                              value: filter,
                              child: Text(
                                '${_label(filter)} (${indices.where((i) => _matches(i, filter)).length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _filter = value == QuestionMapState.current
                                ? null
                                : value;
                            _hovered = _focused = null;
                          });
                          if (_scroll.hasClients) _scroll.jumpTo(0);
                          _revealCurrent();
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Flexible(
          child: Scrollbar(
            controller: _scroll,
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.only(right: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const gap = 8.0;
                  final columns = map.states.length <= 5
                      ? 5
                      : max(
                          1,
                          ((constraints.maxWidth + gap) / (48 + gap)).floor(),
                        );
                  final width =
                      (constraints.maxWidth - (columns - 1) * gap) / columns;
                  final cellWidth = map.states.length <= 5
                      ? min(64.0, width)
                      : width;
                  return visible.isEmpty
                      ? const Text('Nenhuma questão neste filtro.')
                      : Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            for (final i in visible)
                              SizedBox(
                                key: i == map.currentIndex
                                    ? _current
                                    : ValueKey(i),
                                width: cellWidth,
                                height: cellHeight,
                                child: _cell(context, i),
                              ),
                          ],
                        );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (inspected != null && inspected < map.states.length)
          Tooltip(
            message: '${_subject(inspected)} · ${_description(inspected)}',
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.menu_book_outlined, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${inspected + 1} · ${_subject(inspected)}',
                            style: theme.textTheme.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            _description(inspected),
                            style: theme.textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const Divider(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (final state in filters)
              if (indices.any((i) => _matches(i, state)) ||
                  const [
                    QuestionMapState.answered,
                    QuestionMapState.skipped,
                    QuestionMapState.unseen,
                    QuestionMapState.review,
                  ].contains(state))
                _legend(_icon(state), _label(state)),
            _legend(Icons.edit_outlined, 'Anotação'),
          ],
        ),
      ],
    );
  }

  Widget _legend(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );

  Widget _cell(BuildContext context, int i) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tokens = RitmoTokens.of(context);
    final state = _state(i);
    final current = i == map.currentIndex;
    final (background, ink) = switch (state) {
      QuestionMapState.answered => (
        tokens.completedContainer,
        tokens.onCompletedContainer,
      ),
      QuestionMapState.incorrect => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      QuestionMapState.current => (colors.primary, colors.onPrimary),
      QuestionMapState.pending => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      _ => (colors.surfaceContainerLow, colors.onSurface),
    };
    final label =
        'Questão ${i + 1}, ${state.label.toLowerCase()} · ${_subject(i)} · ${_description(i)}';
    final cell = Semantics(
      button: true,
      selected: current,
      label: label,
      excludeSemantics: true,
      onTap: () => map.onSelect(i),
      child: Tooltip(
        message: label,
        child: Focus(
          canRequestFocus: false,
          onFocusChange: (focused) {
            if (focused || _focused == i) {
              setState(() => _focused = focused ? i : null);
            }
          },
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = i),
            onExit: (_) {
              if (_hovered == i) setState(() => _hovered = null);
            },
            child: PressFeedback(
              onPressed: () => map.onSelect(i),
              builder: (press) => OutlinedButton(
                onPressed: press,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 58),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.standard,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      RitmoTokens.actionRadius,
                    ),
                  ),
                  side: BorderSide(
                    color: current || _focused == i
                        ? colors.primary
                        : state == QuestionMapState.unseen
                        ? colors.surfaceContainerLow
                        : colors.outlineVariant,
                    width: _focused == i
                        ? 3
                        : current
                        ? 2
                        : 1,
                  ),
                  backgroundColor: background,
                  foregroundColor: ink,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${i + 1}',
                              maxLines: 1,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: ink,
                              ),
                            ),
                          ),
                          Icon(_icon(state), size: 18),
                        ],
                      ),
                    ),
                    if (_marked(i))
                      const Positioned(
                        top: 2,
                        right: 2,
                        child: Icon(Icons.flag_outlined, size: 12),
                      ),
                    if (_flag(map.annotated, i))
                      const Positioned(
                        top: 2,
                        left: 2,
                        child: Icon(Icons.edit_outlined, size: 12),
                      ),
                    if (_guessed(i))
                      const Positioned(
                        bottom: 2,
                        right: 2,
                        child: Icon(Icons.help_outline, size: 12),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final hovered = _hovered == i;
    return AnimatedContainer(
      duration: Motion.of(context),
      curve: Motion.curve,
      transform: Matrix4.translationValues(
        0,
        hovered && !MediaQuery.disableAnimationsOf(context) ? -2 : 0,
        0,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
        boxShadow: hovered
            ? [
                BoxShadow(
                  color: colors.primary.withValues(alpha: .25),
                  blurRadius: 10,
                  spreadRadius: -6,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: state == QuestionMapState.unseen && !current && _focused != i
          ? CustomPaint(
              foregroundPainter: _DashedOutline(colors.outline),
              child: cell,
            )
          : cell,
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
