import 'dart:js_interop';

@JS('loadEfetiveiGoogle')
external JSPromise<JSAny?> _loadGoogle();

Future<void> loadGoogleSdk() async {
  try {
    await _loadGoogle().toDart;
  } catch (_) {
    throw Exception('GIS indisponível');
  }
}
