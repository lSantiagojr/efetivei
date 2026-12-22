import '../../../app/widgets/app_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../domain/goal.dart';
import 'goal_scope.dart';
import 'onboarding_screen.dart';

/// Abre o formulário do objetivo para editar.
Future<void> openGoalForm(BuildContext context, {bool startWithPdf = false}) {
  final nav = Navigator.of(context, rootNavigator: true);
  return nav.push(
    MaterialPageRoute<void>(
      builder: (_) => OnboardingScreen(
        editing: true,
        startWithPdf: startWithPdf,
        onDone: nav.pop,
      ),
    ),
  );
}

/// Reabre o fluxo de boas-vindas a partir dos ajustes.
Future<void> openFirstAccess(BuildContext context) {
  final nav = Navigator.of(context, rootNavigator: true);
  return nav.push<void>(
    MaterialPageRoute<void>(builder: (_) => OnboardingScreen(onDone: nav.pop)),
  );
}

/// Antes de uma ferramenta que depende do objetivo, avisa o que falta.
///
/// O usuário pode preencher agora ou seguir com o modo "Geral". Retorna
/// `false` só se ele fechar o aviso sem escolher.
Future<bool> ensureGoal(
  BuildContext context,
  List<GoalField> needed,
  String purpose,
) async {
  final goal = GoalScope.of(context).goal;
  final missing = goal?.missing(needed) ?? needed;
  if (missing.isEmpty) return true;
  final names = missing.map((f) => f.label).toList();
  final list = names.length == 1
      ? names.first
      : '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
  final fill = await showAppBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              goal == null ? 'Defina seu objetivo' : 'Falta pouco',
              style: Theme.of(c).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Para montar $purpose do seu jeito, informe $list. '
              'Sem isso, usamos o modo $generalBoard.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Preencher agora'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Usar o modo Geral por enquanto'),
            ),
          ],
        ),
      ),
    ),
  );
  if (fill == null) return false;
  if (fill && context.mounted) await openGoalForm(context);
  return true;
}
