import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../../core/actions/actions.dart';
import '../../planner/data/local_planning.dart';
import '../../planner/data/plan_files.dart';
import '../../planner/domain/import_week.dart';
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

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart' hide GoRouterHelper;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/appearance.dart';
import '../../../app/theme/appearance_screen.dart';
import '../../../app/theme/illustrations.dart';
import '../../account/domain/account.dart';
import '../domain/catalog.dart';
import '../domain/google_profile.dart';
import '../domain/session.dart';
import '../../account/ui/account_screen.dart';
import '../../goal/domain/goal.dart';
import '../../goal/ui/goal_prompt.dart';
import '../../goal/ui/goal_scope.dart';
import '../../mock/domain/mock_exam.dart';
import '../../mock/ui/mock_hub_screen.dart';
import '../../mock/ui/widgets/exam_text.dart';
import 'study_scope.dart';
export 'study_scope.dart';
part 'home.dart';
part 'practice.dart';
part 'bank_practice.dart';
part 'study_suggestions.dart';
part 'plan.dart';
part 'plan_flow.dart';
part 'rooms.dart';
part 'essays.dart';
part 'profile.dart';

enum StudyTab {
  hoje('Hoje', Icons.home_outlined),
  praticar('Praticar', Icons.track_changes),
  plano('Plano', Icons.calendar_month_outlined),
  salas('Salas', Icons.people_outline);

  const StudyTab(this.label, this.icon);
  final String label;
  final IconData icon;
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
  Future<T?> push<T>(Widget screen) => Navigator.of(
    this,
    rootNavigator: true,
  ).push<T>(MaterialPageRoute(builder: (_) => screen));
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
  Widget hint(String text) => Text(
    text,
    style: tt.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.45),
  );
  Widget iconBox(IconData icon, int i) => Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(
      color: tone(i).withValues(alpha: .11),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, color: tone(i), size: 23),
  );
  Widget panel(
    List<Widget> children, {
    EdgeInsets padding = const EdgeInsets.all(16),
    Color? color,
  }) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: color ?? colors.surfaceContainerLow,
      border: Border.all(color: colors.outlineVariant),
      borderRadius: BorderRadius.circular(20),
    ),
    padding: padding,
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
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          iconBox(icon, i),
          gapX,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                hint(sub),
              ],
            ),
          ),
          if (end != null) ...[
            gapX,
            hint(end),
          ] else if (tap != null)
            const Icon(Icons.chevron_right, size: 20),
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
      child: soft
          ? FilledButton.tonal(onPressed: tap, child: body)
          : FilledButton(onPressed: tap, child: body),
    );
  }

  Widget list(List<Widget> children) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(19, 14, 19, 30),
        children: children,
      ),
    ),
  );
}

const gap = SizedBox(height: 12), gapX = SizedBox(width: 11);
const rule = Divider(height: 1);
String _pad(int i) => i.toString().padLeft(2, '0');
String _hour(DateTime t) => '${_pad(t.hour)}:${_pad(t.minute)}';
String _date(DateTime t) => '${_pad(t.day)}/${_pad(t.month)}';
String _clock(int seconds) {
  final n = seconds.clamp(0, 999999);
  return '${n >= 3600 ? "${_pad(n ~/ 3600)}:" : ""}${_pad(n ~/ 60 % 60)}:${_pad(n % 60)}';
}

String _subject(String id) => catalog['SUBJ'][id]['n'];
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

class StudyShell extends StatelessWidget {
  const StudyShell({super.key, required this.shell});
  final StatefulNavigationShell shell;
  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: const _Menu(),
    body: SafeArea(child: shell),
    bottomNavigationBar: NavigationBar(
      height: 68,
      indicatorColor: context.colors.primaryContainer,
      backgroundColor: context.colors.surfaceContainerLow,
      selectedIndex: shell.currentIndex,
      onDestinationSelected: (i) => shell.goBranch(i),
      destinations: [
        for (final t in StudyTab.values)
          NavigationDestination(
            icon: Icon(t.icon),
            selectedIcon: Icon(t.icon, color: context.colors.primary),
            label: t.label,
          ),
      ],
    ),
  );
}

extension on BuildContext {
  Account? get account => ProviderScope.containerOf(this).read(accountProvider);
}
