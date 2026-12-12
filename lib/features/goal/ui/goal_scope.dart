import 'package:flutter/widgets.dart';

import '../domain/goal_controller.dart';

class GoalScope extends InheritedNotifier<GoalController> {
  const GoalScope({
    required GoalController goals,
    required super.child,
    super.key,
  }) : super(notifier: goals);

  static GoalController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GoalScope>()!.notifier!;
}
