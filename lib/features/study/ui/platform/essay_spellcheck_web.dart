import 'dart:js_interop';

@JS('document')
external _DomNode get _document;

extension type _DomNode(JSObject _) implements JSObject {
  external _DomNode? get activeElement;
  external _DomNode? get shadowRoot;
  external String? get tagName;
  external String? get visibilityState;
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
  external void setAttribute(String name, String value);
}

void disableEssaySpellcheck() {
  var node = _document.activeElement;
  while (node != null) {
    final next = node.shadowRoot?.activeElement;
    if (next == null) break;
    node = next;
  }
  if (node?.tagName == 'TEXTAREA' || node?.tagName == 'INPUT') {
    node!.setAttribute('spellcheck', 'false');
    node.setAttribute('autocorrect', 'off');
    node.setAttribute('autocapitalize', 'off');
    node.setAttribute('autocomplete', 'off');
  }
}

@JS('window')
external _DomNode get _window;

void Function() listenEssayPageHide(void Function() callback) {
  final visibility = ((JSAny? event) {
    if (_document.visibilityState == 'hidden') callback();
  }).toJS;
  final hide = ((JSAny? event) => callback()).toJS;
  _document.addEventListener('visibilitychange', visibility);
  _window.addEventListener('pagehide', hide);
  return () {
    _document.removeEventListener('visibilitychange', visibility);
    _window.removeEventListener('pagehide', hide);
  };
}

@JS('localStorage')
external _LocalStorage get _localStorage;

extension type _LocalStorage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

String? readEssayBackup(String key) => _localStorage.getItem(key);

void saveEssayBackup(String key, String value) =>
    _localStorage.setItem(key, value);

void clearEssayBackup(String key) => _localStorage.removeItem(key);
