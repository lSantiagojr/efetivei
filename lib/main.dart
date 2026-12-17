import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'core/drive/drive_client.dart';
import 'core/providers.dart';
import 'features/friends/data/material_friends.dart';
import 'features/friends/domain/social.dart';
import 'features/friends/ui/friends_screen.dart';
import 'features/rooms/data/realtime.dart';
import 'features/rooms/domain/social_connection.dart';
import 'features/rooms/ui/rooms_screen.dart';
import 'features/mock/data/mock_store.dart';
import 'features/questions/data/practice_store.dart';
import 'features/planner/data/plan_store.dart';
import 'features/edital/data/notice_service.dart';
import 'core/actions/preferences.dart';
import 'features/study/data/study_content.dart';
import 'features/study/domain/google_profile.dart';
import 'features/study/domain/session.dart';
import 'features/study/ui/screens.dart';

import 'features/account/data/cloud.dart';
import 'features/account/domain/managed_account.dart';
import 'features/materials/data/local_drive_authorization.dart';
import 'features/materials/data/material_pdf.dart';
import 'features/materials/data/material_server.dart';
import 'features/materials/data/material_store.dart';
import 'features/materials/domain/material_actions.dart';
import 'features/materials/ui/material_providers.dart';
import 'features/goal/data/goal_repository.dart';
import 'features/goal/domain/goal_controller.dart';
import 'features/goal/ui/goal_scope.dart';
import 'features/goal/ui/onboarding_screen.dart';
import 'features/account/ui/account_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in ['AtkinsonHyperlegibleNext', 'BricolageGrotesque']) {
      final text = await rootBundle.loadString('assets/fonts/$font-OFL.txt');
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });
  await loadStudyContent();
  final account = await connectAccount();
  final managed = account is ManagedAccount ? account as ManagedAccount : null;
  final server = account == null ? null : RoomCloud();
  runApp(
    ProviderScope(
      overrides: [
        accountProvider.overrideWithValue(account),
        materialActionsProvider.overrideWith((ref) {
          final client = http.Client();
          ref.onDispose(client.close);
          return MaterialActions(
            DriftMaterialStore(ref.watch(storageProvider)),
            RpcMaterialServer(managed),
            DriveClient(
              client,
              managed?.driveAuthorization ?? const LocalDriveAuthorization(),
            ),
            inspectMaterialPdf,
          );
        }),
        materialSessionProvider.overrideWith(
          (ref) => account?.changes ?? const Stream.empty(),
        ),
        materialFriendsProvider.overrideWithValue(
          server == null ? null : AcceptedFriends(server),
        ),
      ],
      child: Efetivei(server: server),
    ),
  );
}

class Efetivei extends ConsumerStatefulWidget {
  const Efetivei({super.key, this.server});
  final SocialServer? server;
  @override
  ConsumerState<Efetivei> createState() => _AppState();
}

class _AppState extends ConsumerState<Efetivei> {
  final social = SocialConnection();
  final notices = GlobalKey<ScaffoldMessengerState>();
  late final session = Session(
    preferencesRegistry(ref.read(storageProvider)),
    DateTime.now,
    Random(),
    notify,
  );
  late final goalRepository = GoalRepository(
    ref.read(storageProvider),
    DateTime.now,
  );
  late final goals = GoalController(
    goalRegistry(goalRepository),
    goalRepository,
  );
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
    PlanStore(ref.read(storageProvider)).register(session.registry);
    goals.addListener(_loadPlan);
    PracticeStore(
      ref.read(storageProvider),
      session.now,
    ).register(session.registry);
    MockStore(
      ref.read(storageProvider),
      session.now,
    ).register(session.registry);
    noticeActions = NoticeActions(
      ref.read(storageProvider),
      ref.read(serviceProvider),
    )..register(goals.registry);
    retry = AppLifecycleListener(onResume: flush);
    flush();
    load();
  }

  late final NoticeActions noticeActions;
  void _loadPlan() => unawaited(session.planner.load(goals.goal));
  late final AppLifecycleListener retry;
  void flush() {
    unawaited(goals.registry.run('edital.flush', true));
  }

  Future<void> load() async {
    try {
      final storage = ref.read(storageProvider);
      final values = await Future.wait(
        ['appearance', 'theme', 'study', 'avatar'].map(storage.readSetting),
      );
      if (!mounted) return;
      session.restore(values[0] ?? values[1], values[2], values[3]);
      await goals.load();
    } on Exception {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notify();
      });
    }
    if (!mounted) return;
    setState(() => ready = true);
    if (widget.server case final SocialServer server) {
      social.connect(server, (message) {
        if (!mounted || !goals.onboardingSeen) return;
        if (message == null) {
          router.go('/salas');
        } else {
          notices.currentState?.showSnackBar(SnackBar(content: Text(message)));
        }
      });
    }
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
    initialLocation: goals.onboardingSeen ? '/hoje' : '/boas-vindas',
    routes: [
      GoRoute(
        path: '/boas-vindas',
        builder: (context, _) =>
            OnboardingScreen(onDone: () => context.go('/hoje')),
      ),
      GoRoute(
        path: '/amigos',
        builder: (_, _) => ValueListenableBuilder(
          valueListenable: social,
          builder: (_, api, _) => FriendsScreen(api, key: ValueKey(api)),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => StudyShell(shell: shell),
        branches: [
          for (final tab in StudyTab.values)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/${tab.name}',
                  builder: (_, _) => tab != StudyTab.salas
                      ? studyView(tab)
                      : ValueListenableBuilder(
                          valueListenable: social,
                          builder: (_, api, _) => api == null
                              ? studyView(tab)
                              : RoomsScreen(
                                  api,
                                  session,
                                  social,
                                  studyView(tab),
                                  key: ValueKey(api),
                                ),
                        ),
                ),
              ],
            ),
        ],
      ),
    ],
  );
  @override
  void dispose() {
    goals.removeListener(_loadPlan);
    accountChanges?.cancel();
    retry.dispose();
    noticeActions.dispose();
    social.dispose();
    router.dispose();
    session.dispose();
    goals.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !ready
      ? const SizedBox.shrink()
      : ListenableBuilder(
          listenable: session,
          builder: (context, child) {
            final a = session.appearance;
            final icons = a.dark ? Brightness.light : Brightness.dark;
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
              builder: (context, child) =>
                  AnnotatedRegion<SystemUiOverlayStyle>(
                    value: SystemUiOverlayStyle(
                      statusBarIconBrightness: icons,
                      statusBarBrightness: a.dark
                          ? Brightness.dark
                          : Brightness.light,
                      systemNavigationBarColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerLow,
                      systemNavigationBarIconBrightness: icons,
                      systemNavigationBarContrastEnforced: false,
                    ),
                    child: StudyScope(
                      session: session,
                      child: GoalScope(goals: goals, child: child!),
                    ),
                  ),
            );
          },
        );
}
