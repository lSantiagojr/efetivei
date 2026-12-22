import 'dart:async';

import 'package:efetivei/features/account/data/web_google_initialization.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'sem sessão não inicia GIS e com sessão compartilha a inicialização',
    () async {
      final loading = Completer<void>();
      var calls = 0;
      final gis = WebGoogleInitialization(() {
        calls++;
        return loading.future;
      });

      gis.warmUp(hasSession: false);
      expect(calls, 0);
      gis.warmUp(hasSession: true);
      final first = gis.initialize();
      expect(gis.initialize(), same(first));
      expect(calls, 1);
      expect(gis.ready, isFalse);
      loading.complete();
      await first;
      expect(gis.ready, isTrue);
      await gis.initialize();
      expect(calls, 1);
    },
  );

  test('falha de inicialização permite tentar novamente', () async {
    var calls = 0;
    final gis = WebGoogleInitialization(() async {
      if (++calls == 1) throw const FormatException('GIS indisponível');
    });

    await expectLater(gis.initialize(), throwsFormatException);
    expect(gis.ready, isFalse);
    await gis.initialize();
    expect(gis.ready, isTrue);
    expect(calls, 2);
  });
}
