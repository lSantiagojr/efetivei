import 'package:flutter/widgets.dart';

import '../domain/session.dart';

class StudyScope extends InheritedNotifier<Session> {
  const StudyScope({required Session session, required super.child, super.key})
    : super(notifier: session);
  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StudyScope>()!.notifier!;
}
