import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:efetivei/app/theme/app_theme.dart';
import 'package:efetivei/app/layout/desktop_shell.dart';
import 'package:efetivei/app/layout/desktop_navigation.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';

class _Session extends ChangeNotifier implements Session {
  @override
  String get name => 'Marina';

  @override
  Uint8List? get avatar => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final (width, menuWidth) in [
    (400.0, 0.0),
    (1024.0, 80.0),
    (1366.0, 232.0),
    (1920.0, 264.0),
  ]) {
    testWidgets('Navegação em $width dp', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final session = _Session();
      final router = GoRouter(
        initialLocation: '/hoje',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => StudyShell(shell: shell),
            branches: [
              for (final tab in StudyTab.values)
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/${tab.name}',
                      builder: (_, _) => Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Conteúdo ${tab.label}'),
                            Builder(
                              builder: (context) => TextButton(
                                onPressed: () => DesktopNavigation.push<void>(
                                  context,
                                  const Scaffold(
                                    body: Center(child: Text('Detalhes')),
                                  ),
                                ),
                                child: const Text('Abrir detalhes'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(session.dispose);
      final dark = ValueNotifier(false);
      addTearDown(dark.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder<bool>(
          valueListenable: dark,
          builder: (_, enabled, _) => MaterialApp.router(
            routerConfig: router,
            theme: menuWidth == 0
                ? AppTheme.light
                : AppTheme.desktop(AppTheme.light, reduceMotion: true),
            darkTheme: menuWidth == 0
                ? AppTheme.dark
                : AppTheme.desktop(AppTheme.dark, reduceMotion: true),
            themeMode: enabled ? ThemeMode.dark : ThemeMode.light,
            themeAnimationDuration: Duration.zero,
            builder: (_, child) => MediaQuery(
              data: MediaQueryData(
                size: Size(width, 800),
                disableAnimations: true,
              ),
              child: StudyScope(session: session, child: child!),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(NavigationBar),
        menuWidth == 0 ? findsOneWidget : findsNothing,
      );
      final menu = find.byKey(const ValueKey('desktop-menu'));
      if (menuWidth == 0) {
        expect(find.byType(DesktopShell), findsNothing);
      } else {
        expect(tester.getSize(menu).width, menuWidth);
        expect(find.text(menuWidth == 80 ? 'E' : 'Efetivei'), findsOneWidget);
        expect(
          find.text('Minha conta'),
          menuWidth == 80 ? findsNothing : findsOneWidget,
        );
      }
      await tester.tap(find.text('Abrir detalhes'));
      await tester.pumpAndSettle();
      expect(find.text('Detalhes'), findsOneWidget);
      if (menuWidth == 0) {
        expect(menu, findsNothing);
        expect(find.text('Voltar'), findsNothing);
        router.routerDelegate.navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
      } else {
        expect(menu, findsOneWidget);
        await tester.tap(find.text('Voltar'));
        await tester.pumpAndSettle();
        expect(find.text('Detalhes'), findsNothing);
        await tester.tap(find.text('Abrir detalhes'));
        await tester.pumpAndSettle();
      }
      await tester.tap(
        menuWidth == 80
            ? find.byIcon(StudyTab.plano.icon).last
            : find.text('Plano'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Conteúdo Plano'), findsOneWidget);
      expect(find.text('Detalhes'), findsNothing);
      dark.value = true;
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Conteúdo Plano'))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
