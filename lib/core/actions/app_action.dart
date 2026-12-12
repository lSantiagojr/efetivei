import 'dart:async';

import 'action_error.dart';
import 'action_result.dart';

/// Devolve os problemas da entrada; lista vazia significa entrada válida.
typedef ActionValidator<P> = FutureOr<Iterable<ValidationIssue>> Function(
  P params,
);

/// Aplica a regra de negócio a uma entrada já validada.
typedef ActionExecutor<P, R> = FutureOr<ActionResult<R>> Function(P params);

/// Ação nomeada com parâmetros [P] e valor de retorno [R].
///
/// Validador e executor são privados para que [run] seja o único caminho até a
/// execução, sem como pular a validação. Por isso a classe é `final`: cada ação
/// é criada passando as duas funções, e não por herança.
final class AppAction<P, R> {
  /// Lança [ArgumentError] se [name] não seguir o formato `area.verbo`.
  AppAction({
    required this.name,
    required this._validate,
    required this._execute,
  }) {
    if (!_namePattern.hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'Use o formato "area.verbo".');
    }
  }

  static final _namePattern = RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$');

  /// Identificador estável, como `simulado.criar`.
  final String name;

  final ActionValidator<P> _validate;
  final ActionExecutor<P, R> _execute;

  /// Valida [params] e, só se não houver problemas, executa.
  ///
  /// Uma [Exception] vira [UnexpectedError]. Um [Error] indica bug e não é
  /// capturado.
  Future<ActionResult<R>> run(P params) async {
    try {
      final issues = List.of(await _validate(params));
      if (issues.isNotEmpty) {
        return ActionFailure(ValidationError(issues));
      }
      return await _execute(params);
    } on Exception catch (error, stackTrace) {
      return ActionFailure(UnexpectedError(error, stackTrace));
    }
  }

  /// Igual a [run], para quando o tipo dos parâmetros só é conhecido em tempo
  /// de execução.
  Future<ActionResult<R>> runUntyped(Object? params) async {
    if (params is! P) {
      return ActionFailure(
        InvalidParamsError(expected: P, actual: params.runtimeType),
      );
    }
    return run(params);
  }
}
