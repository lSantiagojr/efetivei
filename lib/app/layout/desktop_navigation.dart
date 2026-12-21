import 'package:material_ui/material_ui.dart';

/// Usa o navegador do conteúdo quando disponível e o navegador principal no celular.
class DesktopNavigation extends InheritedWidget {
  const DesktopNavigation({
    super.key,
    required this.navigatorKey,
    required super.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;

  static Future<T?> push<T>(
    BuildContext context,
    Widget screen, {
    int? destination,
  }) {
    final scope = context.getInheritedWidgetOfExactType<DesktopNavigation>();
    final desktop = scope?.navigatorKey.currentState;
    final navigator = desktop ?? Navigator.of(context, rootNavigator: true);
    return navigator.push<T>(
      MaterialPageRoute(
        settings: _DesktopRouteSettings(destination),
        builder: (context) => desktop == null
            ? screen
            : Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Voltar'),
                    ),
                  ),
                  Expanded(child: screen),
                ],
              ),
      ),
    );
  }

  @override
  bool updateShouldNotify(DesktopNavigation oldWidget) =>
      navigatorKey != oldWidget.navigatorKey;
}

// A seleção acompanha a pilha, inclusive ao voltar de um destino interno.
class _DesktopRouteSettings extends RouteSettings {
  const _DesktopRouteSettings(this.destination);

  final int? destination;
}

class DesktopNavigationObserver extends NavigatorObserver {
  DesktopNavigationObserver(this.onDestination);

  final ValueChanged<int?> onDestination;
  final List<Route<dynamic>> _routes = [];

  void _notify() {
    int? destination;
    for (final route in _routes.reversed) {
      final settings = route.settings;
      if (settings is _DesktopRouteSettings && settings.destination != null) {
        destination = settings.destination;
        break;
      }
    }
    onDestination(destination);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) _routes.clear();
    _routes.add(route);
    _notify();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _notify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _notify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0 && newRoute != null) {
      _routes[index] = newRoute;
    }
    _notify();
  }
}
