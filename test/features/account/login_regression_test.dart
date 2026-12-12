import 'dart:async';

import 'package:efetivei/features/account/domain/account.dart';
import 'package:efetivei/features/account/ui/account_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Conta falsa controlada pelo teste: as sessões chegam por [emit], como o
/// stream de mudança de autenticação faria.
class _FakeAccount implements Account {
  @override
  String? get name => null;
  @override
  String? get photoUrl => null;
  _FakeAccount({this.googleEnabled = true, this.codeEnabled = true});

  final _changes = StreamController<String?>.broadcast();
  final requests = <LoginRequest>[];
  Future<void> Function(LoginRequest request)? onSubmit;

  @override
  final bool googleEnabled;
  @override
  final bool codeEnabled;
  String? _email;

  @override
  String? get email => _email;

  @override
  Stream<String?> get changes => _changes.stream;

  void emit(String? email) {
    _email = email;
    _changes.add(email);
  }

  @override
  Future<void> submit(LoginRequest request) async {
    requests.add(request);
    await onSubmit?.call(request);
  }

  Future<void> close() => _changes.close();
}

Future<void> _pumpScreen(WidgetTester tester, Account? account) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [accountProvider.overrideWithValue(account)],
      child: const MaterialApp(home: AccountScreen()),
    ),
  );
}

void main() {
  testWidgets('trocar sessão descarta código e e-mail pendentes', (
    tester,
  ) async {
    final account = _FakeAccount();
    addTearDown(account.close);
    await _pumpScreen(tester, account);
    await tester.enterText(find.byType(TextField), 'nome@exemplo.com');
    await tester.tap(find.text('Receber código'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar código'), findsOneWidget);
    account.emit('outra@exemplo.com');
    await tester.pumpAndSettle();
    account.emit(null);
    await tester.pumpAndSettle();
    expect(find.text('Receber código'), findsOneWidget);
    expect(find.text('nome@exemplo.com'), findsNothing);
    expect(find.textContaining('Confira o código'), findsNothing);
  });
  testWidgets('somente Google: oferece só o botão e envia a etapa google', (
    tester,
  ) async {
    final account = _FakeAccount(codeEnabled: false);
    await _pumpScreen(tester, account);

    expect(find.text('Continuar com Google'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('em configuração'), findsNothing);

    await tester.tap(find.text('Continuar com Google'));
    await tester.pumpAndSettle();

    expect(account.requests.single.step, LoginStep.google);
  });

  testWidgets('somente e-mail: sem botão Google, envia código e confirma', (
    tester,
  ) async {
    final account = _FakeAccount(googleEnabled: false);
    await _pumpScreen(tester, account);

    expect(find.text('Continuar com Google'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nome@exemplo.com');
    await tester.tap(find.text('Receber código'));
    await tester.pumpAndSettle();

    expect(account.requests.single, (
      step: LoginStep.send,
      email: 'nome@exemplo.com',
      code: '',
    ));
    expect(
      find.text('Confira o código enviado ao seu e-mail.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNWidgets(2));

    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.tap(find.text('Confirmar código'));
    await tester.pumpAndSettle();

    expect(account.requests.last, (
      step: LoginStep.verify,
      email: 'nome@exemplo.com',
      code: '123456',
    ));
  });

  testWidgets('entra e sai pelo stream de sessão, sem ação manual', (
    tester,
  ) async {
    final account = _FakeAccount();
    addTearDown(account.close);
    await _pumpScreen(tester, account);

    expect(find.text('Estude sem conta'), findsOneWidget);
    expect(find.text('Receber código'), findsOneWidget);

    account.emit('nome@exemplo.com');
    await tester.pumpAndSettle();

    expect(find.text('nome@exemplo.com'), findsOneWidget);
    expect(find.text('Sair neste dispositivo'), findsOneWidget);
    expect(find.text('Receber código'), findsNothing);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Sair neste dispositivo'));
    await tester.pumpAndSettle();
    expect(account.requests.single.step, LoginStep.logout);

    account.emit(null);
    await tester.pumpAndSettle();

    expect(find.text('Estude sem conta'), findsOneWidget);
    expect(find.text('Sair neste dispositivo'), findsNothing);
    expect(find.text('Receber código'), findsOneWidget);
  });

  testWidgets('toque repetido no envio pendente gera uma única requisição', (
    tester,
  ) async {
    final account = _FakeAccount(googleEnabled: false);
    final gate = Completer<void>();
    account.onSubmit = (_) => gate.future;
    await _pumpScreen(tester, account);

    await tester.enterText(find.byType(TextField), 'nome@exemplo.com');
    await tester.tap(find.text('Receber código'));
    await tester.tap(find.text('Receber código'));
    await tester.tap(find.text('Receber código'));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(account.requests, hasLength(1));

    gate.complete();
    await tester.pumpAndSettle();

    expect(account.requests, hasLength(1));
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('falha mostra mensagem genérica sem expor detalhe interno', (
    tester,
  ) async {
    final account = _FakeAccount(googleEnabled: false);
    account.onSubmit = (_) async {
      throw Exception('SQLSTATE 08006 token=sb_secret_123 host=db.interno');
    };
    await _pumpScreen(tester, account);

    await tester.enterText(find.byType(TextField), 'nome@exemplo.com');
    await tester.tap(find.text('Receber código'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Não foi possível concluir. Confira sua conexão e tente novamente.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('SQLSTATE'), findsNothing);
    expect(find.textContaining('sb_secret'), findsNothing);
    expect(find.textContaining('db.interno'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    final retry = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Receber código'),
    );
    expect(retry.onPressed, isNotNull);
  });
}
