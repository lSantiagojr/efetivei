import '../../../../app/widgets/app_dialog.dart';
import '../../../../app/widgets/press_feedback.dart';
import '../../../../app/layout/breakpoints.dart';
import '../../../../app/layout/desktop_navigation.dart';
import '../../../../app/layout/desktop_page.dart';
import '../../../../app/theme/motion.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../../app/widgets/app_panel.dart';
import '../../../../app/widgets/icon_badge.dart';
import '../../../../app/widgets/option_tile.dart';
import '../../../../app/theme/ritmo_tokens.dart';

Widget stack(List<Widget> items) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  spacing: 10,
  children: items,
);
Widget section(BuildContext c, String title) => Semantics(
  header: true,
  child: Text(title, style: Theme.of(c).textTheme.titleLarge),
);
Widget panel(List<Widget> items, {Color? color}) => Builder(
  builder: (context) {
    final desktop = isDesktop(context);
    final width = MediaQuery.sizeOf(context).width;
    return AppPanel(
      color: color,
      padding: EdgeInsets.all(
        !desktop
            ? 16
            : width >= 1600
            ? 22
            : width >= 1200
            ? 18
            : 14,
      ),
      margin: desktop ? EdgeInsets.zero : const EdgeInsets.only(bottom: 14),
      child: stack(items),
    );
  },
);
Widget heading(BuildContext c, IconData icon, String title) => Row(
  children: [
    IconBadge(icon, color: Theme.of(c).colorScheme.primary),
    const SizedBox(width: 12),
    Expanded(child: section(c, title)),
  ],
);
Widget page(List<Widget> children, {Key? key}) => SafeArea(
  child: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(
        key: key,
        padding: const EdgeInsets.all(RitmoTokens.pageInset),
        children: children,
      ),
    ),
  ),
);
Widget button(String text, VoidCallback? action, {bool primary = false}) =>
    Builder(
      builder: (context) => isDesktop(context)
          ? _DesktopSocialButton(text: text, action: action, primary: primary)
          : _plainButton(text, action, primary),
    );

class _DesktopSocialButton extends StatefulWidget {
  const _DesktopSocialButton({
    required this.text,
    required this.action,
    required this.primary,
  });
  final String text;
  final VoidCallback? action;
  final bool primary;

  @override
  State<_DesktopSocialButton> createState() => _DesktopSocialButtonState();
}

class _DesktopSocialButtonState extends State<_DesktopSocialButton> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = hovered && widget.action != null;
    final raised = active && widget.primary;
    final colors = Theme.of(context).colorScheme;
    final duration = Motion.of(context, Motion.fast);
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
        Size(48, RitmoTokens.actionHeight),
      ),
      animationDuration: duration,
      overlayColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered)
            ? (widget.primary ? colors.onPrimary : colors.primary).withValues(
                alpha: .07,
              )
            : null,
      ),
      side: widget.primary
          ? null
          : WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.hovered)
                  ? BorderSide(color: colors.primary.withValues(alpha: .4))
                  : null,
            ),
    );
    final label = Text(widget.text, textAlign: TextAlign.center);
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.curve,
        transform: Matrix4.translationValues(0, raised ? -1 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
          boxShadow: raised
              ? [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: .24),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: PressFeedback(
          onPressed: widget.action,
          builder: (press) => widget.primary
              ? FilledButton(style: style, onPressed: press, child: label)
              : OutlinedButton(style: style, onPressed: press, child: label),
        ),
      ),
    );
  }
}

Widget _plainButton(String text, VoidCallback? action, bool primary) {
  final child = Text(text, textAlign: TextAlign.center);
  const style = ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48)));
  return primary
      ? FilledButton(style: style, onPressed: action, child: child)
      : OutlinedButton(style: style, onPressed: action, child: child);
}

Widget pick(
  String title,
  bool chosen,
  VoidCallback? select, {
  String? hint,
  bool multi = false,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: OptionTile(
    leading: Icon(
      multi
          ? (chosen ? Icons.check_box : Icons.check_box_outline_blank)
          : (chosen
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked),
    ),
    onTap: select,
    state: chosen ? OptionState.selected : OptionState.neutral,
    child: Builder(
      builder: (c) => stack([
        Text(title, style: Theme.of(c).textTheme.titleMedium),
        if (hint != null) Text(hint, style: Theme.of(c).textTheme.bodyMedium),
      ]),
    ),
  ),
);
Widget notice(String message) => Semantics(
  liveRegion: true,
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(message),
  ),
);
void inform(BuildContext c, String text) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
Future<void> copyCode(BuildContext c, String code) async {
  try {
    await Clipboard.setData(ClipboardData(text: code));
  } on PlatformException {
    if (c.mounted) {
      inform(c, 'Não foi possível copiar. Selecione o código manualmente.');
    }
    return;
  }
  if (c.mounted) inform(c, 'Código copiado.');
}

Future<bool> confirm(
  BuildContext c,
  String title,
  String body,
  String action,
) async =>
    await showAppDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Voltar'),
          ),
          button(action, () => Navigator.pop(d, true), primary: true),
        ],
      ),
    ) ??
    false;
Future<T?> showScreen<T>(BuildContext c, Widget screen) =>
    DesktopNavigation.push<T>(c, screen);

List<Widget> socialDesktopActions(
  BuildContext context,
  List<Widget> actions, {
  bool back = true,
}) => [
  if (back &&
      context.getInheritedWidgetOfExactType<DesktopNavigation>() == null &&
      Navigator.canPop(context))
    TextButton.icon(
      onPressed: () => Navigator.maybePop(context),
      icon: const Icon(Icons.arrow_back),
      label: const Text('Voltar'),
    ),
  ...actions,
];

Widget socialDesktopPage(
  BuildContext context,
  String title,
  List<Widget> leading,
  List<Widget> trailing, {
  List<Widget> actions = const [],
  bool back = true,
  String? subtitle,
  bool independentScroll = false,
  Key? leadingKey,
  List<Widget> below = const [],
}) => DesktopPage(
  title: title,
  subtitle: subtitle,
  actions: socialDesktopActions(context, actions, back: back),
  body: independentScroll && trailing.isNotEmpty
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: socialLeadingFlex(context),
              child: ListView(key: leadingKey, children: [stack(leading)]),
            ),
            SizedBox(width: socialColumnGap(context)),
            Expanded(flex: 100, child: ListView(children: [stack(trailing)])),
          ],
        )
      : ListView(
          children: [
            if (trailing.isEmpty)
              stack(leading)
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: socialLeadingFlex(context),
                    child: stack(leading),
                  ),
                  SizedBox(width: socialColumnGap(context)),
                  Expanded(flex: 100, child: stack(trailing)),
                ],
              ),
            if (below.isNotEmpty) ...[
              SizedBox(height: socialColumnGap(context)),
              stack(below),
            ],
          ],
        ),
);

bool socialDesktop(BuildContext context) => isDesktop(context);

double socialColumnGap(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return width >= 1600
      ? 16
      : width >= 1200
      ? 12
      : 10;
}

int socialLeadingFlex(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return width >= 1600
      ? 116
      : width >= 1200
      ? 112
      : 110;
}
