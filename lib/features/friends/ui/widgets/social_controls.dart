import '../../../../app/widgets/app_dialog.dart';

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
Widget panel(List<Widget> items, {Color? color}) =>
    AppPanel(color: color, child: stack(items));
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
Widget button(String text, VoidCallback? action, {bool primary = false}) {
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
Future<T?> showScreen<T>(BuildContext c, Widget screen) => Navigator.of(
  c,
  rootNavigator: true,
).push<T>(MaterialPageRoute(builder: (_) => screen));
