/// Motivo tipado de uma ação não ter sido concluída.
///
/// É `sealed` para que quem trata o erro cubra todos os casos no `switch`.
sealed class ActionError {
  const ActionError();
}

/// Um problema encontrado na entrada de uma ação.
final class ValidationIssue {
  const ValidationIssue({
    required this.code,
    required this.message,
    this.field,
  });

  /// Identificador estável, para tratar o problema sem depender do texto.
  final String code;

  /// Texto para a pessoa usuária.
  final String message;

  /// Parâmetro com problema, ou `null` quando vale para a entrada toda.
  final String? field;
}

/// A validação recusou a entrada e nada foi executado.
final class ValidationError extends ActionError {
  ValidationError(Iterable<ValidationIssue> issues)
    : issues = List.unmodifiable(issues);

  final List<ValidationIssue> issues;
}

/// A entrada era válida, mas uma regra de negócio impediu a execução.
final class RuleError extends ActionError {
  const RuleError({required this.code, required this.message});

  final String code;
  final String message;
}

/// Não há ação registrada com o nome pedido.
final class UnknownActionError extends ActionError {
  const UnknownActionError(this.name);

  final String name;
}

/// Os parâmetros não são do tipo esperado pela ação.
final class InvalidParamsError extends ActionError {
  const InvalidParamsError({required this.expected, required this.actual});

  final Type expected;
  final Type actual;
}

/// A validação ou a execução lançou uma [Exception].
final class UnexpectedError extends ActionError {
  const UnexpectedError(this.cause, this.stackTrace);

  final Exception cause;
  final StackTrace stackTrace;
}
