import 'package:material_ui/material_ui.dart';

const desktopBreakpoint = 960.0;
const expandedDesktopBreakpoint = 1200.0;
const wideDesktopBreakpoint = 1600.0;

bool isDesktop(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= desktopBreakpoint;

double desktopMenuWidth(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= wideDesktopBreakpoint) return 264;
  if (width >= expandedDesktopBreakpoint) return 232;
  return 80;
}

/// Margem lateral das páginas no desktop.
double desktopPageInset(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= wideDesktopBreakpoint) return 48;
  if (width >= expandedDesktopBreakpoint) return 32;
  return 20;
}
