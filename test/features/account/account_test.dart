import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/account/domain/account.dart';
import 'package:efetivei/features/account/ui/account_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FakeAccount implements Account {
  @override
  String? get name => null;
  @override
  String? get photoUrl => null;
  @override
  String? email;
  @override
  bool googleEnabled = true;
  @override
  bool codeEnabled = true;
  @override
  Stream<String?> get changes => const Stream.empty();
  final requests = <LoginRequest>[];
  @override
  Future<void> submit(LoginRequest r) async {
    requests.add(r);
  }
}

void main() {
  testWidgets('não oferece provedores pendentes', (tester) async {
    final account = FakeAccount()
      ..googleEnabled = false
      ..codeEnabled = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [accountProvider.overrideWithValue(account)],
        child: const MaterialApp(home: AccountScreen()),
      ),
    );
    expect(find.textContaining('em configuração'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });
  test('apenas HTTPS com chave pública', () {
    const key = 'sb_publishable_example';
    expect(validCloud('https://example.supabase.co', key), isTrue);
    expect(validCloud('http://example.supabase.co', key), isFalse);
    expect(
      validCloud('https://example.supabase.co', 'sb_secret_test'),
      isFalse,
    );
    expect(validCloud('', ''), isFalse);
  });
  test('valida antes de solicitar autenticação', () async {
    final account = FakeAccount();
    final action = loginAction(account);
    for (final r in [
      (step: LoginStep.send, email: 'abc', code: ''),
      (step: LoginStep.verify, email: 'a@b.com', code: '12'),
    ]) {
      expect(await action.run(r), isA<ActionFailure<bool>>());
    }
    expect(account.requests, isEmpty);
    for (final step in LoginStep.values) {
      expect(
        await action.run((step: step, email: 'a@b.com', code: '123456')),
        isA<ActionSuccess<bool>>(),
      );
    }
    expect(account.requests.map((e) => e.step), LoginStep.values);
  });
  testWidgets(
    'sem configuração, mantém estudo local e não oferece login inativo',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: AccountScreen())),
      );
      expect(find.textContaining('modo local'), findsOneWidget);
      expect(find.text('Continuar com Google'), findsNothing);
    },
  );
  testWidgets('solicita e confirma código para o mesmo e-mail', (tester) async {
    final account = FakeAccount();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [accountProvider.overrideWithValue(account)],
        child: const MaterialApp(home: AccountScreen()),
      ),
    );
    await tester.enterText(find.byType(TextField), 'nome@exemplo.com');
    await tester.tap(find.text('Receber código'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '12345678');
    await tester.tap(find.text('Confirmar código'));
    await tester.pumpAndSettle();
    expect(account.requests.last, (
      step: LoginStep.verify,
      email: 'nome@exemplo.com',
      code: '12345678',
    ));
  });
}
