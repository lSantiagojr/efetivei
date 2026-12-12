import 'action_error.dart';
import 'action_result.dart';
import 'app_action.dart';

/// Lançado ao registrar um nome já em uso. É erro de programação.
final class DuplicateActionError extends Error {
  DuplicateActionError(this.name);

  final String name;

  @override
  String toString() => 'DuplicateActionError: "$name" já está registrada.';
}

/// Lista central de ações, identificadas pelo nome.
final class ActionRegistry {
  final Map<String, AppAction<Object?, Object?>> _actions = {};

  /// Nomes registrados, na ordem de registro.
  List<String> get names => List.unmodifiable(_actions.keys);

  /// Lança [DuplicateActionError] sem substituir a ação já registrada.
  void register<P, R>(AppAction<P, R> action) {
    if (_actions.containsKey(action.name)) {
      throw DuplicateActionError(action.name);
    }
    _actions[action.name] = action;
  }

  /// Executa pelo nome. Quem já tem a [AppAction] em mãos deve preferir
  /// [AppAction.run], que mantém os tipos.
  Future<ActionResult<Object?>> run(String name, Object? params) async {
    final action = _actions[name];
    if (action == null) {
      return ActionFailure(UnknownActionError(name));
    }
    return action.runUntyped(params);
  }
}
