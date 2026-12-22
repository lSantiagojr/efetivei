import 'dart:js_interop';

// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

void Function() listenPageHide(void Function() onHide) {
  final listener = ((web.Event _) {
    // visibilitychange já dispara onHide no Flutter.
    if (web.document.visibilityState != 'hidden') onHide();
  }).toJS;
  web.window.addEventListener('pagehide', listener);
  return () => web.window.removeEventListener('pagehide', listener);
}
