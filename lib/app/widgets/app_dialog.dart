import 'package:material_ui/material_ui.dart';

import '../layout/breakpoints.dart';
import '../theme/motion.dart';

/// Usa a transição desktop e preserva a apresentação Material no celular.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  AnimationStyle? animationStyle,
}) {
  if (!isDesktop(context)) {
    return showDialog<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      useRootNavigator: useRootNavigator,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : animationStyle,
    );
  }

  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Theme.of(context).colorScheme.shadow.withValues(alpha: .4),
    transitionDuration: Motion.of(context, const Duration(milliseconds: 240)),
    pageBuilder: (context, _, _) =>
        SafeArea(child: themes.wrap(Builder(builder: builder))),
    transitionBuilder: (context, animation, secondary, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final progress = Motion.spring.transform(animation.value);
      return Opacity(
        opacity: animation.value,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - progress)),
          child: Transform.scale(scale: .96 + .04 * progress, child: child),
        ),
      );
    },
  );
}

/// Mantém a folha modal no celular e usa um diálogo com largura limitada no desktop.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = false,
  bool useSafeArea = false,
  bool isScrollControlled = false,
  bool? showDragHandle,
}) {
  if (!isDesktop(context)) {
    return showModalBottomSheet<T>(
      context: context,
      builder: builder,
      useRootNavigator: useRootNavigator,
      useSafeArea: useSafeArea,
      isScrollControlled: isScrollControlled,
      showDragHandle: showDragHandle,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
    );
  }
  return showAppDialog<T>(
    context: context,
    useRootNavigator: true,
    builder: (context) => Dialog(
      constraints: BoxConstraints(
        maxWidth: 560,
        maxHeight: MediaQuery.sizeOf(context).height * .9,
      ),
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: Builder(builder: builder),
    ),
  );
}
