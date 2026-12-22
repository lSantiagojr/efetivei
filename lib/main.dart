import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'app/theme/app_system_bars.dart';
import 'app/layout/breakpoints.dart';
import 'app/theme/app_theme.dart';
import 'app/theme/appearance.dart';
import 'app/theme/motion.dart';
import 'core/drive/drive_client.dart';
import 'core/providers.dart';
import 'core/actions/actions.dart';
import 'features/friends/data/material_friends.dart';
import 'features/friends/domain/social.dart';
import 'features/friends/ui/friends_screen.dart';
import 'features/rooms/data/realtime.dart';
import 'features/rooms/domain/social_connection.dart';
import 'features/rooms/ui/rooms_screen.dart';
import 'features/mock/data/mock_store.dart';
import 'features/mock/domain/exam_paper.dart';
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
import 'features/account/domain/sync_account.dart';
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
import 'features/sync/data/app_data_drive.dart';
import 'features/sync/data/local_sync_store.dart';
import 'features/sync/data/platform/page_hide.dart';
import 'features/study/data/essay_drafts.dart';
import 'features/sync/domain/sync_controller.dart';
import 'features/sync/domain/sync_engine.dart';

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
  const Efetivei({super.key, this.server, this.now = DateTime.now});
  final SocialServer? server;
  final DateTime Function() now;
  @override
  ConsumerState<Efetivei> createState() => _AppState();
}

class _AppState extends ConsumerState<Efetivei> {
  final social = SocialConnection();
  final notices = GlobalKey<ScaffoldMessengerState>();
  late final session = Session(
    preferencesRegistry(ref.read(storageProvider)),
    widget.now,
    Random(),
    notify,
    essayProfile: () => ref.read(accountProvider)?.email ?? 'local',
  );
  late final goalRepository = GoalRepository(
    ref.read(storageProvider),
    session.now,
  );
  late final goals = GoalController(
    goalRegistry(goalRepository),
    goalRepository,
  );
  (Appearance, bool, bool)? _themeKey;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;
  bool ready = false;
  bool preferencesRestored = false;
  SyncController? sync;
  http.Client? syncHttp;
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
    registerEssayDrafts(session.registry, ref.read(storageProvider));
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
    _configureSync();
    retry = AppLifecycleListener(
      onResume: () {
        flush();
        unawaited(sync?.automatic());
      },
      onHide: () => unawaited(sync?.automatic(afterPending: true)),
      onExitRequested: () async {
        await sync?.automatic(afterPending: true);
        return AppExitResponse.exit;
      },
    );
    stopPageHide = listenPageHide(
      () => unawaited(sync?.automatic(afterPending: true)),
    );
    flush();
    load();
  }

  late final NoticeActions noticeActions;
  void _loadPlan() => unawaited(session.planner.load(goals.goal));
  late final AppLifecycleListener retry;
  late final void Function() stopPageHide;
  void flush() {
    unawaited(goals.registry.run('edital.flush', true));
  }

  void _configureSync() {
    final account = ref.read(accountProvider);
    if (account is! SyncAccount) return;
    final authorization = (account as SyncAccount).syncAuthorization;
    final client = syncHttp = http.Client();
    final storage = ref.read(storageProvider);
    final local = LocalSyncStore(
      storage,
      DateTime.now,
      prepareQuestions: () async {
        final actions = ActionRegistry();
        PracticeStore(storage, DateTime.now).register(actions);
        if (await actions.run('practice.open', true) is ActionFailure) {
          throw const FormatException('Banco de questões indisponível.');
        }
      },
      loadAnnulled: () async => {
        for (final paper in decodePapers(
          await rootBundle.loadString(papersAsset),
        ))
          for (final (i, item) in paper.items.indexed)
            if (item.annulled?.content case final content?)
              (paper.id, i): jsonEncode(content),
      },
    );
    sync = SyncController(
      SyncEngine(
        AppDataDrive(
          DriveClient(client, authorization),
          authorization,
          local.reserveUpload,
        ),
        local,
      ),
      DateTime.now,
      beforeSync: () => session.saved,
      afterMerge: () async {
        if (!mounted) return;
        await session.saved;
        if (!mounted) return;
        await _restoreStudy();
        if (!mounted) return;
        await goals.load();
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _restoreStudy() async {
    if (!mounted) return;
    preferencesRestored = false;
    final storage = ref.read(storageProvider);
    final values = await Future.wait(
      ['appearance', 'theme', 'study', 'avatar'].map(storage.readSetting),
    );
    if (!mounted) return;
    session.restore(values[0] ?? values[1], values[2], values[3]);
    preferencesRestored = true;
  }

  Future<void> load() async {
    try {
      await _restoreStudy();
    } on Exception {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) notify();
      });
    }
    if (!mounted) return;
    try {
      await goals.load();
    } on Exception {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          notices.currentState?.showSnackBar(
            const SnackBar(
              content: Text('Não foi possível carregar seu objetivo.'),
            ),
          );
        }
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
      final controller = sync;
      var previousOwner = controller?.owner;
      unawaited(() async {
        await controller?.load();
        if (!mounted) return;
        await controller?.automatic();
        if (mounted && preferencesRestored) {
          await adoptAccountProfile(session, account);
        }
      }());
      accountChanges = account.changes.listen((email) {
        final owner = controller?.owner;
        final changed = owner != previousOwner;
        previousOwner = owner;
        if (changed) controller?.identityChanged();
        if (email != null && (changed || controller == null)) {
          unawaited(() async {
            await controller?.automatic(afterPending: true);
            if (mounted && preferencesRestored) {
              await adoptAccountProfile(session, account);
            }
          }());
        }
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
    stopPageHide();
    sync?.dispose();
    syncHttp?.close();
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
      : ProviderScope(
          overrides: [syncProvider.overrideWithValue(sync)],
          child: ListenableBuilder(
            listenable: session,
            builder: (context, child) {
              final a = session.appearance;
              final desktop = isDesktop(context);
              final reduceMotion = MediaQuery.disableAnimationsOf(context);
              final themeKey = (a, desktop, reduceMotion);
              if (_themeKey != themeKey) {
                ThemeData routedTheme(bool dark) {
                  final theme = a.buildTheme(dark);
                  return desktop
                      ? AppTheme.desktop(theme, reduceMotion: reduceMotion)
                      : theme;
                }

                _lightTheme = routedTheme(false);
                _darkTheme = routedTheme(true);
                _themeKey = themeKey;
              }

              return MaterialApp.router(
                locale: const Locale('pt', 'BR'),
                supportedLocales: const [Locale('pt', 'BR')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                title: 'Efetivei',
                debugShowCheckedModeBanner: false,
                scaffoldMessengerKey: notices,
                theme: _lightTheme,
                darkTheme: _darkTheme,
                themeAnimationDuration: reduceMotion
                    ? Duration.zero
                    : desktop
                    ? Motion.theme
                    : kThemeAnimationDuration,
                themeAnimationCurve: desktop ? Motion.curve : Curves.linear,
                themeMode: a.dark ? ThemeMode.dark : ThemeMode.light,
                routerConfig: router,
                builder: (context, child) => AppSystemBars(
                  child: StudyScope(
                    session: session,
                    child: GoalScope(goals: goals, child: child!),
                  ),
                ),
              );
            },
          ),
        );
}
