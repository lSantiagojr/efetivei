import 'package:material_ui/material_ui.dart';

import 'breakpoints.dart';

/// Use como corpo da tela; o body recebe a altura restante e controla a rolagem.
class DesktopPage extends StatelessWidget {
  const DesktopPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.body,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= wideDesktopBreakpoint;
    final expanded = width >= expandedDesktopBreakpoint;
    final inset = desktopPageInset(context);
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 1600 : 1296),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            inset,
            wide ? 20 : 12,
            inset,
            wide
                ? 48
                : expanded
                ? 36
                : 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Folga à direita para as ações fixas do topo do shell.
              Padding(
                padding: const EdgeInsets.only(right: 96),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.headlineMedium),
                        if (subtitle != null)
                          Text(subtitle!, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                    if (actions.isNotEmpty)
                      Wrap(spacing: 12, runSpacing: 8, children: actions),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
