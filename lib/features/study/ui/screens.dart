import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:pdfrx/pdfrx.dart';

import '../data/essay_drafts.dart';
import '../domain/essay_draft.dart';
import '../domain/essay_samples.dart';
import 'platform/essay_spellcheck.dart';

import '../../../app/widgets/action_button.dart';
import '../../stats/domain/companion.dart';

import 'package:uuid/uuid.dart';

import '../../../core/actions/actions.dart';
import '../../planner/data/local_planning.dart';
import '../../planner/data/plan_files.dart';
import '../../planner/data/plan_store.dart' show planKey;
import '../../planner/domain/import_week.dart';
import '../../planner/domain/availability.dart';
import '../domain/day_study.dart';
import '../../planner/domain/plan_exchange.dart';
import '../../planner/ui/plan_exchange_screen.dart';
import '../../planner/domain/plan_controller.dart';
import '../../planner/domain/plan_edits.dart';
import '../../planner/domain/plan_routine.dart';
import '../../planner/domain/study_calendar.dart';
import '../../planner/domain/study_method.dart'
    show dailyCapMessage, emergencyMessage, feasibilityMessage;
import '../../planner/ui/plan_setup_screen.dart';
import '../../planner/domain/study_activity.dart';
import '../../planner/domain/study_insights.dart';
import '../../questions/data/practice_store.dart';
import '../../questions/domain/practice_queue.dart';
import '../../questions/domain/question_display.dart';
import '../../questions/domain/question_round.dart';
import '../../questions/ui/content_picker.dart';
import '../../questions/ui/question_player.dart';

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart' hide GoRouterHelper;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_shell.dart';
import '../../../app/layout/desktop_navigation.dart';
import '../../../app/widgets/app_dialog.dart';
import '../../../app/theme/adaptive_layout.dart';
import '../../../app/theme/appearance.dart';
import '../../../app/theme/appearance_screen.dart';
import '../../../app/theme/illustrations.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/press_feedback.dart';
import '../../../app/widgets/rise_in.dart';
import '../../../app/widgets/icon_badge.dart';
import '../../../app/widgets/smooth_progress.dart';
import '../../account/domain/account.dart';
import '../../catalog/data/catalog_asset.dart';
import '../domain/catalog.dart';
import '../domain/google_profile.dart';
import '../domain/session.dart';
import '../domain/trail_sessions.dart';
import '../../account/ui/account_screen.dart';
import '../../goal/domain/goal.dart';
import '../../goal/ui/goal_prompt.dart';
import '../../goal/ui/goal_scope.dart';
import '../../mock/domain/mock_exam.dart';
import '../../mock/ui/mock_format.dart' show formatClock;
import '../../mock/ui/mock_hub_screen.dart';
import '../../rooms/ui/room_invite_art.dart';
import '../../stats/ui/stats_screen.dart';
import 'study_scope.dart';
export 'study_scope.dart';
part 'home.dart';
part 'practice.dart';
part 'practice_desktop.dart';
part 'bank_practice.dart';
part 'study_suggestions.dart';
part 'plan.dart';
part 'plan_flow.dart';
part 'trail_practice.dart';
part 'rooms.dart';
part 'essays.dart';
part 'essay_desktop.dart';
part 'profile.dart';

enum StudyTab {
  hoje('Hoje', Icons.home_outlined, Icons.home_rounded),
  praticar('Praticar', Icons.bolt_outlined, Icons.bolt),
  plano('Plano', Icons.calendar_month_outlined, Icons.calendar_month),
  salas('Salas', Icons.people_outline, Icons.people);

  const StudyTab(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

Widget studyView(StudyTab tab) => switch (tab) {
  StudyTab.hoje => const _Home(),
  StudyTab.praticar => const _Practice(),
  StudyTab.plano => const _Plan(),
  StudyTab.salas => const _Rooms(),
};

extension _Look on BuildContext {
  Session get s => StudyScope.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  Color tone(int i) => Illustration.tone(colors, i);
  void message(String text) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  Future<T?> push<T>(Widget screen) => screen is QuestionPlayerScreen
      ? Navigator.of(
          this,
          rootNavigator: true,
        ).push<T>(MaterialPageRoute(builder: (_) => screen))
      : DesktopNavigation.push<T>(
          this,
          screen,
          destination: switch (screen) {
            _Stats() => 4,
            MaterialsScreen() => 5,
            AccountScreen() => 6,
            _ => null,
          },
        );
  void page(String title, WidgetBuilder builder) => push(
    Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(child: Builder(builder: builder)),
    ),
  );
  Widget heading(String name) => Padding(
    padding: const EdgeInsets.only(bottom: 16, top: 4),
    child: Text(name, style: tt.headlineSmall),
  );
  Widget label(String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 10),
    child: Text(text, style: tt.titleMedium),
  );
  Widget hint(String text, {Color? color}) => Text(
    text,
    style: tt.bodySmall?.copyWith(color: color ?? colors.onSurfaceVariant),
  );
  Widget panelHint(String text) =>
      hint(text, color: Illustration.panelHint(colors));
  Widget iconBox(IconData icon, int i) => IconBadge(icon, color: tone(i));
  Widget panel(
    List<Widget> children, {
    EdgeInsets padding = const EdgeInsets.all(16),
    Color? color,
    double radius = RitmoTokens.panelRadius,
    VoidCallback? tap,
  }) => AppPanel(
    padding: padding,
    color: color,
    radius: radius,
    onTap: tap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget line(
    IconData icon,
    String title,
    String sub, {
    int i = 0,
    String? end,
    VoidCallback? tap,
  }) => InkWell(
    onTap: tap,
    borderRadius: BorderRadius.circular(RitmoTokens.actionRadius),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          iconBox(icon, i),
          gapX,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: tt.titleSmall),
                hint(sub),
              ],
            ),
          ),
          if (end != null) ...[
            gapX,
            hint(end),
          ] else if (tap != null)
            Icon(Icons.chevron_right, size: 20, color: colors.onSurfaceVariant),
        ],
      ),
    ),
  );
  Widget action(
    String name,
    VoidCallback? tap, {
    bool soft = false,
    IconData? icon,
  }) {
    final body = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 7)],
        Flexible(child: Text(name, textAlign: TextAlign.center)),
      ],
    );
    return SizedBox(
      width: double.infinity,
      child: ActionButton(tonal: soft, onPressed: tap, child: body),
    );
  }

  Widget list(List<Widget> children, {ScrollController? scroll}) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: !isDesktop(this)
            ? 620
            : MediaQuery.sizeOf(this).width >= wideDesktopBreakpoint
            ? 1600
            : 1296,
      ),
      child: ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(
          isDesktop(this) ? desktopPageInset(this) : RitmoTokens.pageInset,
          12,
          isDesktop(this) ? desktopPageInset(this) : RitmoTokens.pageInset,
          28,
        ),
        children: children,
      ),
    ),
  );
}

const gap = SizedBox(height: 12), gapX = SizedBox(width: 11);
const rule = Divider(height: 1);
String _pad(int i) => i.toString().padLeft(2, '0');
String _date(DateTime t) => '${_pad(t.day)}/${_pad(t.month)}';
String _clock(int seconds) {
  final n = seconds.clamp(0, 999999);
  return '${n >= 3600 ? "${_pad(n ~/ 3600)}:" : ""}${_pad(n ~/ 60 % 60)}:${_pad(n % 60)}';
}

Future<Uint8List?> _image(BuildContext c, ImageSource src) async {
  try {
    final file = await ImagePicker().pickImage(
      source: src,
      maxWidth: 1800,
      maxHeight: 2200,
      imageQuality: 86,
    );
    if (file == null) return null;
    if (await file.length() > 5500000) throw const FormatException();
    return await file.readAsBytes();
  } on Exception {
    if (c.mounted) {
      c.message('Não foi possível abrir a imagem. Selecione uma foto menor.');
    }
    return null;
  }
}

class StudyShell extends StatefulWidget {
  const StudyShell({super.key, required this.shell});
  final StatefulNavigationShell shell;
  @override
  State<StudyShell> createState() => _StudyShellState();
}

class _StudyShellState extends State<StudyShell>
    with SingleTickerProviderStateMixin {
  late final fade = AnimationController(vsync: this, value: 1);
  final desktopNavigator = GlobalKey<NavigatorState>();
  int? desktopDestination;
  late final desktopObserver = DesktopNavigationObserver((value) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && desktopDestination != value) {
        setState(() => desktopDestination = value);
      }
    });
  });

  void clearDesktopPages() {
    desktopNavigator.currentState?.popUntil((route) => route.isFirst);
    setState(() => desktopDestination = null);
  }

  @override
  void didUpdateWidget(StudyShell old) {
    super.didUpdateWidget(old);
    if (old.shell.currentIndex != widget.shell.currentIndex) {
      final duration = Motion.of(context);
      if (duration == Duration.zero) {
        fade.value = 1;
      } else {
        fade
          ..duration = duration
          ..forward(from: .3);
      }
    }
  }

  @override
  void dispose() {
    fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desktop = isDesktop(context);
    final content = FadeTransition(opacity: fade, child: widget.shell);
    return DesktopNavigation(
      navigatorKey: desktopNavigator,
      child: Scaffold(
        drawer: const _Menu(),
        body: SafeArea(
          child: desktop
              ? Builder(
                  builder: (c) {
                    final session = c.s;
                    return DesktopShell(
                      selectedIndex:
                          desktopDestination ?? widget.shell.currentIndex,
                      destinations: [
                        for (final tab in StudyTab.values)
                          (
                            label: tab.label,
                            icon: tab.icon,
                            activeIcon: tab.activeIcon,
                            onTap: () {
                              clearDesktopPages();
                              widget.shell.goBranch(tab.index);
                            },
                          ),
                        (
                          label: 'Estatísticas',
                          icon: Icons.bar_chart,
                          activeIcon: Icons.bar_chart,
                          onTap: () {
                            clearDesktopPages();
                            _stats(c);
                          },
                        ),
                        (
                          label: 'Materiais',
                          icon: Icons.folder_outlined,
                          activeIcon: Icons.folder,
                          onTap: () {
                            clearDesktopPages();
                            _library(c);
                          },
                        ),
                      ],
                      avatar: _avatar(session.avatar, 44),
                      name: session.name,
                      onAccount: () {
                        clearDesktopPages();
                        c.push<void>(const AccountScreen());
                      },
                      onMenu: Scaffold.of(c).openDrawer,
                      onTheme: () => session.style(
                        session.appearance.copyWith(
                          dark: !session.appearance.dark,
                        ),
                      ),
                      child: NavigatorPopHandler<Object?>(
                        onPopWithResult: (result) {
                          final navigator = desktopNavigator.currentState;
                          if (navigator != null && navigator.canPop()) {
                            navigator.pop(result);
                          }
                        },
                        child: HeroControllerScope.none(
                          child: Navigator(
                            key: desktopNavigator,
                            observers: [desktopObserver],
                            pages: [
                              MaterialPage<void>(
                                key: const ValueKey('desktop-content'),
                                child: content,
                              ),
                            ],
                            onDidRemovePage: (_) {},
                          ),
                        ),
                      ),
                    );
                  },
                )
              : content,
        ),
        bottomNavigationBar: desktop
            ? null
            : NavigationBar(
                selectedIndex: widget.shell.currentIndex,
                onDestinationSelected: (i) => widget.shell.goBranch(i),
                destinations: [
                  for (final t in StudyTab.values)
                    NavigationDestination(
                      icon: Icon(t.icon),
                      selectedIcon: Icon(t.activeIcon),
                      label: t.label,
                    ),
                ],
              ),
      ),
    );
  }
}

extension on BuildContext {
  Account? get account => ProviderScope.containerOf(this).read(accountProvider);
}
