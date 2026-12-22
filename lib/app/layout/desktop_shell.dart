import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';
import 'breakpoints.dart';

typedef DesktopDestination = ({
  String label,
  IconData icon,
  IconData activeIcon,
  VoidCallback onTap,
});

class DesktopShell extends StatelessWidget {
  const DesktopShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.avatar,
    required this.name,
    required this.onAccount,
    required this.onMenu,
    required this.onTheme,
    required this.child,
  });

  final List<DesktopDestination> destinations;
  final int selectedIndex;
  final Widget avatar;
  final String name;
  final VoidCallback onAccount;
  final VoidCallback onMenu;
  final VoidCallback onTheme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = desktopMenuWidth(context);
    final compact = width == 80;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        SizedBox(
          key: const ValueKey('desktop-menu'),
          width: width,
          child: Material(
            color: colors.surfaceContainerLow,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(right: BorderSide(color: colors.outlineVariant)),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 8 : 16,
                  24,
                  compact ? 8 : 16,
                  20,
                ),
                child: CustomScrollView(
                  slivers: [
                    SliverList.list(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 28),
                          child: Text(
                            compact ? 'E' : 'Efetivei',
                            textAlign: compact
                                ? TextAlign.center
                                : TextAlign.start,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: colors.primary,
                              fontFamily: AppTheme.displayFont,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1,
                            ),
                          ),
                        ),
                        for (final (index, destination)
                            in destinations.indexed) ...[
                          if (index == 4) const Divider(height: 24),
                          _MenuItem(
                            label: destination.label,
                            icon: Icon(
                              index == selectedIndex
                                  ? destination.activeIcon
                                  : destination.icon,
                              size: 22,
                            ),
                            compact: compact,
                            selected: index == selectedIndex,
                            onTap: destination.onTap,
                          ),
                        ],
                      ],
                    ),
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: _MenuItem(
                            label: 'Minha conta',
                            title: name,
                            icon: avatar,
                            compact: compact,
                            onTap: onAccount,
                            selected: selectedIndex == destinations.length,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          // As ações ficam por cima do conteúdo, no canto, para o título
          // começar perto do topo.
          child: Stack(
            children: [
              Positioned.fill(child: child),
              Positioned(
                top: 8,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Mais opções',
                      onPressed: onMenu,
                      icon: const Icon(Icons.more_horiz),
                    ),
                    IconButton(
                      tooltip: 'Alternar tema',
                      onPressed: onTheme,
                      icon: Icon(
                        theme.brightness == Brightness.dark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MenuItem extends StatefulWidget {
  const _MenuItem({
    required this.label,
    required this.icon,
    required this.compact,
    required this.onTap,
    this.title,
    this.selected = false,
  });

  final String label;
  final String? title;
  final Widget icon;
  final bool compact;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_MenuItem> createState() => _MenuItemState();
}

class _MenuItemState extends State<_MenuItem> {
  bool hovered = false;
  bool focused = false;
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = Motion.of(context, Motion.step);
    final radius = BorderRadius.circular(RitmoTokens.actionRadius);
    final foreground = widget.selected ? colors.primary : colors.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        label: widget.label,
        selected: widget.selected,
        button: true,
        child: Tooltip(
          message: widget.label,
          excludeFromSemantics: true,
          child: AnimatedContainer(
            duration: duration,
            decoration: BoxDecoration(
              borderRadius: radius,
              color: widget.selected
                  ? colors.primaryContainer
                  : hovered
                  ? colors.primaryContainer.withValues(alpha: .75)
                  : null,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: radius,
              border: focused
                  ? Border.all(color: colors.primary, width: 3)
                  : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: radius,
                hoverColor: colors.primary.withValues(alpha: 0),
                onHover: (value) => setState(() => hovered = value),
                onFocusChange: (value) => setState(() => focused = value),
                onHighlightChanged: (value) => setState(() => pressed = value),
                onTap: widget.onTap,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    AnimatedScale(
                      scale: widget.selected ? 1 : 0,
                      alignment: Alignment.centerLeft,
                      duration: Motion.of(
                        context,
                        const Duration(milliseconds: 300),
                      ),
                      curve: Motion.spring,
                      child: Container(
                        width: 4,
                        height: 28,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.compact ? 0 : 12,
                      ),
                      child: AnimatedScale(
                        duration: Motion.of(
                          context,
                          const Duration(milliseconds: 70),
                        ),
                        scale: pressed && duration != Duration.zero ? .97 : 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 52),
                          child: Row(
                            mainAxisAlignment: widget.compact
                                ? MainAxisAlignment.center
                                : MainAxisAlignment.start,
                            children: [
                              AnimatedScale(
                                scale: hovered && duration != Duration.zero
                                    ? 1.12
                                    : 1,
                                duration: duration,
                                curve: Motion.spring,
                                child: IconTheme.merge(
                                  data: IconThemeData(color: foreground),
                                  child: widget.icon,
                                ),
                              ),
                              if (!widget.compact) ...[
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.title ?? widget.label,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(color: foreground),
                                      ),
                                      if (widget.title != null)
                                        Text(
                                          widget.label,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
