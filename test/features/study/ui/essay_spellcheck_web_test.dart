@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:efetivei/features/study/ui/platform/essay_spellcheck.dart';
import 'package:flutter_test/flutter_test.dart';

@JS('document')
external _Document get _document;

@JS('window')
external _Window get _window;

@JS('Event')
extension type _Event._(JSObject _) implements JSObject {
  external factory _Event(String type);
}

extension type _Window(JSObject _) implements JSObject {
  external void dispatchEvent(_Event event);
}

extension type _Document(JSObject _) implements JSObject {
  external _Element get body;
  external _Element createElement(String tag);
}

extension type _Element(JSObject _) implements JSObject {
  external void appendChild(_Element child);
  external void focus();
  external void remove();
  external String? getAttribute(String name);
}

void main() {
  test('atributos do corretor sobrevivem a troca do elemento ativo', () {
    for (final tag in ['textarea', 'input']) {
      final element = _document.createElement(tag);
      _document.body.appendChild(element);
      addTearDown(() => element.remove());
      element.focus();
      disableEssaySpellcheck();
      expect(element.getAttribute('spellcheck'), 'false');
      for (final attr in ['autocorrect', 'autocapitalize', 'autocomplete']) {
        expect(element.getAttribute(attr), 'off');
      }
      element.remove();
    }
  });

  test('pagehide guarda e descarta copia sincronamente no navegador', () {
    const key = 'essay.local.web-test';
    addTearDown(() => clearEssayBackup(key));
    final stop = listenEssayPageHide(() => saveEssayBackup(key, ' texto  '));
    addTearDown(stop);
    _window.dispatchEvent(_Event('pagehide'));
    expect(readEssayBackup(key), ' texto  ');
    clearEssayBackup(key);
    expect(readEssayBackup(key), isNull);
  });
}
