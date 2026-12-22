import 'dart:async';

class WebGoogleInitialization {
  WebGoogleInitialization(this._initialize);
  final Future<void> Function() _initialize;
  Future<void>? _pending;
  bool ready = false;

  Future<void> initialize() =>
      _pending ??= Future<void>.sync(_initialize).then<void>(
        (_) {
      ready = true;
        },
        onError: (Object error, StackTrace stack) {
          _pending = null;
          Error.throwWithStackTrace(error, stack);
        },
      );

  void warmUp({required bool hasSession}) {
    if (hasSession) unawaited(initialize().catchError((Object _) {}));
  }
}
