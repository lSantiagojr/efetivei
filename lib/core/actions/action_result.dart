import 'action_error.dart';

/// Resultado de uma ação: valor em caso de sucesso, ou erro tipado.
sealed class ActionResult<T> {
  const ActionResult();
}

final class ActionSuccess<T> extends ActionResult<T> {
  const ActionSuccess(this.value);

  final T value;
}

final class ActionFailure<T> extends ActionResult<T> {
  const ActionFailure(this.error);

  final ActionError error;
}
