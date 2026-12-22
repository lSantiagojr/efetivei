import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/theme/illustrations.dart';
import '../../../app/theme/motion.dart';
import '../../../app/layout/breakpoints.dart';
import '../../../app/widgets/count_up.dart';
import '../../../app/widgets/rise_in.dart';
import '../domain/report.dart';
import '../../friends/domain/social.dart';
import 'avatar.dart';

class Podium extends StatelessWidget {
  const Podium(this.report, {super.key});
  const Podium.example({super.key}) : report = null;
  final RoomReport? report;

  static const List<Json> _example = [
    {'id': 'lia', 'name': 'Lia', 'rank': 1, 'correct': 9},
    {'id': 'caio', 'name': 'Caio', 'rank': 2, 'correct': 8},
    {'id': 'bia', 'name': 'Bia', 'rank': 3, 'correct': 7},
  ];
  @override
  Widget build(BuildContext context) {
    final look = RitmoTokens.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final people = report?.podium ?? _example;
    final ranking = report?.ranking ?? _example;
    final total = report?.questions.length ?? 10;
    final ownId = report?.me['id'];
    final desktop = isDesktop(context);
    final highest = people.isEmpty ? 0 : people.last['rank'] as int;
    Widget place(Json p) {
      final rank = p['rank'] as int;
      final order = highest - rank;
      final (bg, fg, medal) = switch (rank) {
        1 => (colors.tertiaryContainer, colors.onTertiaryContainer, 'Ouro'),
        2 => (colors.surfaceContainerHighest, colors.onSurface, 'Prata'),
        _ => (colors.secondaryContainer, colors.onSecondaryContainer, 'Bronze'),
      };
      final (light, dark, ink) = podiumMetal(context, rank);
      final textColor = desktop ? ink : fg;
      return RiseIn(
        order: order,
        distance: 110,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RiseIn(
              order: order + 1,
              child: desktop
                  ? Column(
                      children: [
                        if (rank == 1) _Crown(color: light),
                        _MedalAvatar(
                          person: p,
                          color: light,
                          winner: rank == 1,
                        ),
                      ],
                    )
                  : RoomAvatar(p, radius: rank == 1 ? 32 : 24),
            ),
            Text(
              '${displayName(p)}${desktop && p['id'] == ownId ? ' · Você' : ''}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: desktop && p['id'] == ownId
                    ? podiumMetal(context, 1).$1
                    : look.onHighlight,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                4,
                10,
                4,
                desktop ? 20 + (3 - rank) * 28.0 : 12 + (3 - rank) * 22.0,
              ),
              decoration: BoxDecoration(
                color: desktop ? null : bg,
                gradient: desktop
                    ? LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [light, dark],
                      )
                    : null,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
              ),
              child: _MedalShine(
                enabled: desktop,
                child: DefaultTextStyle(
                  style: theme.textTheme.titleSmall!.copyWith(color: textColor),
                  child: Column(
                    children: [
                      RiseIn(
                        order: order + 2,
                        child: desktop
                            ? TweenAnimationBuilder<double>(
                                tween: Tween(
                                  begin: MediaQuery.disableAnimationsOf(context)
                                      ? 1
                                      : 0,
                                  end: 1,
                                ),
                                duration: Motion.of(context, Motion.slow),
                                curve: Motion.curve,
                                builder: (_, value, child) => Transform.rotate(
                                  angle: (1 - value) * 6.283185,
                                  child: child,
                                ),
                                child: Icon(
                                  Icons.workspace_premium,
                                  color: textColor,
                                  size: 36,
                                  semanticLabel: medal,
                                ),
                              )
                            : Icon(
                                Icons.workspace_premium,
                                color: fg,
                                semanticLabel: medal,
                              ),
                      ),
                      Text(
                        '$rankº',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: textColor,
                        ),
                      ),
                      CountUp(
                        p['correct'],
                        order: order + 1,
                        suffix: ' de $total',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(RitmoTokens.highlightRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: desktop ? null : look.highlight,
          gradient: desktop
              ? RadialGradient(
                  center: Alignment.topCenter,
                  radius: 1.3,
                  colors: [
                    ColorTween(
                      begin: look.highlight,
                      end: look.onHighlight,
                    ).lerp(.26)!,
                    look.highlight,
                  ],
                )
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
          child: Column(
            children: [
              Semantics(
                header: true,
                child: Text(
                  report?.message ?? 'Pódio de exemplo · 10 questões',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: look.onHighlight,
                  ),
                ),
              ),
              if (desktop &&
                  ranking.isNotEmpty &&
                  ranking.where((p) => p['rank'] == 1).length == 1)
                Text(
                  '${displayName(ranking.first)} venceu esta rodada',
                  style: TextStyle(color: look.onHighlight),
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

class _Crown extends StatelessWidget {
  const _Crown({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Coroa do primeiro lugar',
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.celebration),
      builder: (_, value, child) => Transform.translate(
        offset: Offset(0, -4 * math.sin(math.pi * value)),
        child: child,
      ),
      child: CustomPaint(
        size: const Size(32, 28),
        painter: _CrownPainter(color),
      ),
    ),
  );
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .12, size.height * .82)
      ..lineTo(0, size.height * .22)
      ..lineTo(size.width * .32, size.height * .48)
      ..lineTo(size.width * .5, 0)
      ..lineTo(size.width * .68, size.height * .48)
      ..lineTo(size.width, size.height * .22)
      ..lineTo(size.width * .88, size.height * .82)
      ..close();
    final paint = Paint()..color = color;
    canvas.drawPath(path, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * .12,
          size.height * .87,
          size.width * .76,
          size.height * .13,
        ),
        const Radius.circular(2),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_CrownPainter oldDelegate) => color != oldDelegate.color;
}

class _MedalAvatar extends StatelessWidget {
  const _MedalAvatar({
    required this.person,
    required this.color,
    required this.winner,
  });
  final Json person;
  final Color color;
  final bool winner;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Motion.of(context, Motion.celebration),
    child: RoomAvatar(person, radius: winner ? 40 : 30),
    builder: (_, t, child) => Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 3),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: .4),
            blurRadius: winner ? 12 + 10 * math.sin(math.pi * t) : 8,
          ),
        ],
      ),
      child: child,
    ),
  );
}

class _MedalShine extends StatelessWidget {
  const _MedalShine({required this.enabled, required this.child});
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled || MediaQuery.disableAnimationsOf(context)) return child;
    final light = RitmoTokens.of(context).onHighlight;
    return ClipRect(
      child: Stack(
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: -1.8, end: 1.8),
                duration: Motion.of(context, Motion.celebration),
                curve: Motion.curve,
                builder: (_, position, _) => Align(
                  alignment: Alignment(position, 0),
                  child: FractionallySizedBox(
                    widthFactor: .3,
                    heightFactor: 1,
                    child: Transform.rotate(
                      angle: -.25,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              light.withValues(alpha: 0),
                              light.withValues(alpha: .24),
                              light.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

(Color, Color, Color) podiumMetal(BuildContext context, int rank) {
  final colors = Theme.of(context).colorScheme;
  final base = switch (rank) {
    1 => Illustration.tones[6],
    2 => colors.outline,
    _ => Illustration.tones[1],
  };
  final tint = ColorTween(begin: base, end: Illustration.white);
  final light = tint.lerp(.72)!;
  final dark = tint.lerp(.42)!;
  return (light, dark, Illustration.readableText(base, dark));
}
