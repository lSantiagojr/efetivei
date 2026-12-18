import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/app/theme/appearance.dart';
import 'package:efetivei/core/drive/drive_client.dart';
import 'package:efetivei/features/account/domain/account.dart';
import 'package:efetivei/features/account/domain/managed_account.dart';
import 'package:efetivei/features/account/ui/account_screen.dart';
import 'package:efetivei/features/materials/domain/material_actions.dart';
import 'package:efetivei/features/materials/ui/material_providers.dart';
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

class _ManagedAccount extends FakeAccount implements ManagedAccount {
  @override
  final driveAuthorization = _FakeDriveAuthorization();
  @override
  String get socialUserId => 'account-id';
  int deletions = 0;

  @override
  Future<void> deleteAccount() async {
    deletions++;
  }

  @override
  Future<Object?> socialRpc(String name, Map<String, dynamic> params) async =>
      throw StateError(name);
}

class _FakeDriveAuthorization implements DriveAuthorization {
  @override
  String get ownerId => 'account-id';
  @override
  bool connected = false;
  @override
  Future<void> connect() async => connected = true;
  @override
  Future<void> disconnect() async => connected = false;
  @override
  Future<String> token({String? rejected}) async => throw StateError('token');
}

class _AccountMaterials implements MaterialActions {
  bool denyRevocation = false;

  @override
  late final deleteAccount =
      AppAction<
        ({bool allowPublicLinks, Future<void> Function() delete}),
        bool
      >(
        name: 'materials.revoke_for_account_deletion',
        validate: (_) => [],
        execute: (input) async {
          if (denyRevocation && !input.allowPublicLinks) {
            return const ActionFailure(
              RuleError(
                code: MaterialActions.publicLinks,
                message: 'Links ativos',
              ),
            );
          }
          await input.delete();
          return const ActionSuccess(true);
        },
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Minha conta conecta, desconecta e confirma exclusão em 320 dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final account = _ManagedAccount()..email = 'pessoa@example.com';
    final materials = _AccountMaterials();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountProvider.overrideWithValue(account),
          materialActionsProvider.overrideWithValue(materials),
        ],
        child: MaterialApp(
          theme: const Appearance(dark: true).buildTheme(true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: const AccountScreen(),
        ),
      ),
    );
    Future<void> press(String label) async {
      final control = find.text(label);
      await tester.scrollUntilVisible(control, 60);
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }

    await press('Conectar Drive');
    expect(account.driveAuthorization.connected, isTrue);
    await press('Desconectar Drive');
    expect(account.driveAuthorization.connected, isFalse);
    await press('Excluir conta');
    expect(account.deletions, 0);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(account.deletions, 0);
    // Com o segundo aviso aberto, a barra de progresso anima sem parar.
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    materials.denyRevocation = true;
    await press('Excluir conta');
    await tester.tap(find.text('Excluir minha conta'));
    await settle();
    expect(find.text('Links públicos podem continuar ativos'), findsOneWidget);
    expect(account.deletions, 0);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(account.deletions, 0);
    await press('Excluir conta');
    await tester.tap(find.text('Excluir minha conta'));
    await settle();
    await tester.tap(find.text('Excluir mesmo assim'));
    await tester.pumpAndSettle();
    expect(account.deletions, 1);
    expect(tester.takeException(), isNull);
  });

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
