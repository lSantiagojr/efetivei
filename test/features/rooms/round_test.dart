import 'package:flutter_test/flutter_test.dart';

import 'contract_check.dart' as contract;
import 'scenarios.dart';

void main() {
  test(
    'Novo anfitrião escolhe matérias sem interromper o relógio',
    transferPlan,
  );
  test('Broadcast, reconexão e oito segundos de correção', eventsAndRecovery);
  test('Contrato de resultado', contract.main);
  for (final pace in ['timed', 'host', 'exam']) {
    for (final visibility in ['open', 'anonymous']) {
      test(
        'Três clientes · $pace · $visibility',
        () => scenario(pace, visibility),
      );
    }
  }
}
