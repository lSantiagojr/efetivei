import 'package:material_ui/material_ui.dart';

import 'breakpoints.dart';

/// Use dentro de uma página rolável, com duas colunas de altura natural.
class DesktopSplit extends StatelessWidget {
  const DesktopSplit({
    super.key,
    required this.leading,
    required this.trailing,
  });

  final Widget leading;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final gap = width >= wideDesktopBreakpoint
        ? 32.0
        : width >= expandedDesktopBreakpoint
        ? 24.0
        : 16.0;
    if (!isDesktop(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          leading,
          SizedBox(height: gap),
          trailing,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 135, child: leading),
        SizedBox(width: gap),
        Expanded(flex: 100, child: trailing),
      ],
    );
  }
}
