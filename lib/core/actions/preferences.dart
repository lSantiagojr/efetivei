import 'actions.dart';
import '../db/database.dart';

ActionRegistry preferencesRegistry(AppDatabase store) {
  final registry = ActionRegistry();
  for (final key in ['theme', 'appearance', 'study', 'avatar']) {
    registry.register(
      AppAction<String, String>(
        name: '$key.select',
        validate: (value) =>
            (key == 'theme'
                ? !const {'light', 'dark'}.contains(value)
                : value.isEmpty || value.length > 8000000)
            ? const [
                ValidationIssue(
                  code: 'invalid',
                  message: 'Preferência inválida',
                ),
              ]
            : const [],
        execute: (value) async {
          await store.saveSetting(key, value);
          return ActionSuccess(value);
        },
      ),
    );
  }
  return registry;
}
