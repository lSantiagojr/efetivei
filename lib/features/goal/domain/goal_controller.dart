import 'package:flutter/foundation.dart';

import '../../../core/actions/actions.dart';
import 'goal.dart';
import '../../catalog/domain/exam_catalog.dart';

/// Leitura do objetivo e do catálogo. A escrita vai pelas ações.
abstract interface class GoalSource {
  Future<Goal?> activeGoal();
  Future<List<SubjectOption>> subjects();
  Future<bool> onboardingSeen();
}

/// Estado do objetivo para as telas. Recarrega depois de cada ação.
class GoalController extends ChangeNotifier {
  GoalController(this.registry, this.source);
  final ActionRegistry registry;
  final GoalSource source;

  Goal? goal;
  List<SubjectOption> subjects = const [];
  bool onboardingSeen = false;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> load() async {
    goal = await source.activeGoal();
    subjects = await source.subjects();
    onboardingSeen = await source.onboardingSeen();
    if (!_disposed) notifyListeners();
  }

  String subjectName(String id) => subjects
      .firstWhere((s) => s.id == id, orElse: () => SubjectOption(id, id))
      .name;

  Future<ActionResult<Object?>> _run(String name, Object params) async {
    final result = await registry.run(name, params);
    if (result is ActionSuccess) await load();
    return result;
  }

  Future<ActionResult<Object?>> ensureSubjects(
    List<CatalogSubject> items, {
    required bool custom,
  }) => _run('catalog.ensure_subjects', (items: items, custom: custom));
  Future<ActionResult<Object?>> save(Goal next) => _run('goal.save', next);
  Future<ActionResult<Object?>> addSubject(String name) =>
      _run('subject.add', name);
  Future<ActionResult<Object?>> finish(OnboardingOutcome outcome) =>
      _run('onboarding.finish', outcome);
}
