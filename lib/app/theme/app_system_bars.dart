import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class AppSystemBars extends StatelessWidget {
  const AppSystemBars({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final icons = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    final background = theme.colorScheme.surfaceContainerLow;
    final style = SystemUiOverlayStyle(
      statusBarBrightness: brightness,
      statusBarIconBrightness: icons,
      systemNavigationBarColor: background,
      systemNavigationBarIconBrightness: icons,
      systemNavigationBarContrastEnforced: false,
    );
    final inset = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? MediaQuery.paddingOf(context).bottom
        : 0.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: inset == 0
          ? child
          : Stack(
              fit: StackFit.expand,
              children: [
                child,
                // Em edge-to-edge, o app desenha atrás da barra transparente.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: inset,
                  child: IgnorePointer(
                    child: AnnotatedRegion<SystemUiOverlayStyle>(
                      value: style,
                      child: ColoredBox(color: background),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
