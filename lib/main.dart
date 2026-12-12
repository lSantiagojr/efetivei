import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/providers.dart';
import 'core/actions/preferences.dart';
import 'features/study/domain/google_profile.dart';
import 'features/study/domain/session.dart';
import 'features/study/ui/screens.dart';

import 'features/account/data/cloud.dart';
import 'features/account/ui/account_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final account = await connectAccount();
  runApp(
    ProviderScope(
      overrides: [accountProvider.overrideWithValue(account)],
      child: const Efetivei(),
    ),
  );
}

class Efetivei extends ConsumerStatefulWidget {
  const Efetivei({super.key});
  @override
  ConsumerState<Efetivei> createState() => _AppState();
}

class _AppState extends ConsumerState<Efetivei> {
  final notices = GlobalKey<ScaffoldMessengerState>();
  late final session = Session(
    preferencesRegistry(ref.read(storageProvider)),
    DateTime.now,
    Random(),
    notify,
  )..seed();
  bool ready = false;
  void notify() {
    notices.currentState?.showSnackBar(
      const SnackBar(
        content: Text('Não foi possível acessar suas preferências.'),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final storage = ref.read(storageProvider);
      final values = await Future.wait(
        ['appearance', 'theme', 'study', 'avatar'].map(storage.readSetting),
      );
      if (!mounted) return;
      session.restore(values[0] ?? values[1], values[2], values[3]);
    } on Exception {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notify();
      });
    }
    if (mounted) setState(() => ready = true);
    // No login, preenche nome e foto do perfil se ainda não foram escolhidos.
    final account = ref.read(accountProvider);
    if (account != null) {
      unawaited(adoptAccountProfile(session, account));
      accountChanges = account.changes.listen((email) {
        if (email != null) unawaited(adoptAccountProfile(session, account));
      });
    }
  }

  StreamSubscription<String?>? accountChanges;

  late final router = GoRouter(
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
                  builder: (_, _) => studyView(tab),
                ),
              ],
            ),
        ],
      ),
    ],
  );
  @override
  void dispose() {
    accountChanges?.cancel();
    router.dispose();
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !ready
      ? const SizedBox.shrink()
      : ListenableBuilder(
          listenable: session,
          builder: (context, child) {
            final a = session.appearance;
            return MaterialApp.router(
              locale: const Locale('pt', 'BR'),
              supportedLocales: const [Locale('pt', 'BR')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              title: 'Efetivei',
              debugShowCheckedModeBanner: false,
              scaffoldMessengerKey: notices,
              theme: a.buildTheme(false),
              darkTheme: a.buildTheme(true),
              themeMode: a.dark ? ThemeMode.dark : ThemeMode.light,
              routerConfig: router,
              builder: (_, child) =>
                  StudyScope(session: session, child: child!),
            );
          },
        );
}
