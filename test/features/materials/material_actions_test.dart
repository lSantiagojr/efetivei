import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/core/drive/drive_client.dart';
import 'package:efetivei/features/account/domain/managed_account.dart';
import 'package:efetivei/features/friends/domain/social.dart';
import 'package:efetivei/features/friends/ui/friends_screen.dart';
import 'package:efetivei/features/materials/data/material_server.dart';
import 'package:efetivei/features/materials/data/material_store.dart';
import 'package:efetivei/features/materials/domain/material.dart';
import 'package:efetivei/features/materials/domain/material_actions.dart';
import 'package:efetivei/features/materials/ui/material_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _file = '0123456789abcd';

class _Authorization implements DriveAuthorization {
  @override
  String ownerId = 'owner';
  @override
  bool connected = false;
  @override
  Future<void> connect() async => connected = true;
  @override
  Future<void> disconnect() async => connected = false;
  @override
  Future<String> token({String? rejected}) async => 'fake';
}

class _Server implements ManagedAccount {
  _Server(this.driveAuthorization);
  @override
  final DriveAuthorization driveAuthorization;
  final friends = <String>{};
  final calls = <String>[];
  String? sharedId;
  String? sharedTitle;
  int sharedSize = 0;
  bool denyShare = false;
  bool received = true;
  bool hanging = false;
  @override
  String? socialUserId = 'owner';
  @override
  Future<void> deleteAccount() async {
    calls.add('delete_account');
    socialUserId = null;
    friends.clear();
  }

  @override
  Future<Object?> socialRpc(String name, Map<String, dynamic> params) async {
    calls.add(name);
    if (hanging) return Completer<Object?>().future;
    switch (name) {
      case 'share_material':
        if (denyShare) {
          throw const MaterialProblem('Permissão negada pelo servidor.');
        }
        expect(
          params.keys,
          unorderedEquals(['id', 'title', 'drive_file_id', 'bytes', 'friends']),
        );
        expect(params['drive_file_id'], _file);
        sharedId = params['id'] as String;
        sharedTitle = params['title'] as String;
        sharedSize = params['bytes'] as int;
        friends.addAll((params['friends'] as List).cast<String>());
        return {'id': sharedId};
      case 'my_shared_materials':
        if (sharedId == null) return [];
        return [
          {
            'id': sharedId,
            'friends': friends.toList(),
            'title': sharedTitle,
            'drive_file_id': _file,
            'bytes': sharedSize,
          },
        ];
      case 'unshare_material':
        friends.remove(params['friend']);
        return {'ok': true};
      case 'delete_material':
        friends.clear();
        sharedId = null;
        return {'ok': true};
      case 'shared_with_me':
        return [
          if (received)
            {
              'id': 'shared',
              'title': 'Aula',
              'bytes': 10,
              'link': 'https://drive.google.com/file/d/$_file/view',
              'owner': {'id': 'other', 'name': 'Dono', 'photo': null},
            },
        ];
    }
    throw StateError(name);
  }
}

class _Friends implements SocialServer {
  _Friends(this.order);
  final List<String> order;
  @override
  String get user => 'owner';
  @override
  Stream<String?> get changes => const Stream.empty();
  @override
  Stream<int> watch(String room) => const Stream.empty();
  @override
  Future<Object?> request(String rpc, Json args) async {
    if (rpc == 'remove_friend') {
      order.add(rpc);
      return {'ok': true};
    }
    return switch (rpc) {
      'list_friends' => [
        if (!order.contains('remove_friend'))
          {'id': 'a', 'name': 'Amiga', 'status': 'accepted'},
      ],
      'my_friend_code' => {'code': 'ABCD1234'},
      _ => throw StateError(rpc),
    };
  }
}

void main() {
  final sample = Uint8List.fromList(utf8.encode('%PDF-falso'));
  late AppDatabase db;
  late DriftMaterialStore store;
  late _Authorization auth;
  late _Server server;
  late MaterialActions actions;
  late bool link, full, trashed;
  late String download, driveName;
  late int downloads, downloadStatus;
  late bool rejectPdf;
  late bool pendingTrashed, denyRevocation;
  late int generated;
  late List<String> order;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    store = DriftMaterialStore(db);
    auth = _Authorization();
    server = _Server(auth);
    link = false;
    full = false;
    trashed = false;
    downloads = 0;
    download = '%PDF-falso';
    downloadStatus = 200;
    driveName = '';
    rejectPdf = false;
    pendingTrashed = false;
    denyRevocation = false;
    generated = 0;
    order = [];
    final mock = MockClient((req) async {
      final path = req.url.path;
      if (req.url.host == 'drive.usercontent.google.com') {
        downloads++;
        return http.Response(download, downloadStatus);
      }
      if (path.endsWith('/permissions/anyone') && req.method == 'DELETE') {
        order.add('revoke');
        if (denyRevocation) return http.Response('', 403);
        link = false;
        return http.Response('', 204);
      }
      if (path.endsWith('/permissions')) {
        if (req.method == 'POST') {
          link = true;
          expect(jsonDecode(req.body)['allowFileDiscovery'], false);
        }
        return http.Response(
          jsonEncode({
            'permissions': [
              if (link)
                {
                  'id': 'anyone',
                  'type': 'anyone',
                  'role': 'reader',
                  'allowFileDiscovery': false,
                },
            ],
          }),
          200,
        );
      }
      if (req.method == 'PATCH') {
        final data = jsonDecode(req.body) as Map<String, dynamic>;
        if (data['name'] case final String name) driveName = name;
        if (data['trashed'] == true) trashed = true;
        return http.Response('{}', 200);
      }
      if (req.url.queryParameters['alt'] == 'media') {
        expect(req.headers['authorization'], 'Bearer fake');
        return http.Response(download, downloadStatus);
      }
      if (path.endsWith('/generateIds')) {
        if (++generated > 1) {
          return http.Response('{"ids":["replacement_id"]}', 200);
        }
        return http.Response('{"ids":["$_file"]}', 200);
      }
      if (path.endsWith('/$_file') && req.method == 'GET' && pendingTrashed) {
        return http.Response('{"size":"10","trashed":true}', 200);
      }
      if (path == '/drive/v3/files') {
        return http.Response('{"files":[{"id":"folder"}]}', 200);
      }
      if (req.method == 'POST' && path.startsWith('/upload')) {
        if (pendingTrashed && jsonDecode(req.body)['id'] == _file) {
          return http.Response('', 409);
        }
        return http.Response(
          '',
          200,
          headers: {
            'location': 'https://www.googleapis.com/upload?upload_id=test',
          },
        );
      }
      if (req.method == 'PUT') {
        return full
            ? http.Response('storageQuotaExceeded', 403)
            : http.Response('{"id":"$_file"}', 200);
      }
      throw StateError(path);
    });
    actions = MaterialActions(
      store,
      RpcMaterialServer(server),
      DriveClient(mock, auth),
      (_) async {
        if (rejectPdf) throw const FormatException('PDF corrompido');
      },
    );
  });

  Future<String> add() async => ((await actions.add.run((
    title: 'Resumo',
    bytes: sample,
  ))) as ActionSuccess<String>).value;
  MaterialTransfer transfer(String id) =>
      (id: id, cancel: UploadCancellation(), progress: (_) {});

  testWidgets('RPC de material expira em dez segundos', (tester) async {
    server.hanging = true;
    var finished = false;
    unawaited(
      actions.received().then<void>(
        (_) => finished = true,
        onError: (Object _) => finished = true,
      ),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(finished, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(finished, isTrue);
  });

  test('BUG-019: v6 Drive materials remain visible after migration', () async {
    final dir = Directory.systemTemp.createTempSync('materials-v6-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('database.sqlite'));
    final old = AppDatabase(NativeDatabase(file));
    final oldStore = DriftMaterialStore(old);
    final String id;
    try {
      id = await oldStore.add('Resumo', sample);
      await oldStore.pending(id, 'old-account-uuid', _file);
      await oldStore.moved(id, _file);
      await old.customStatement(
        'ALTER TABLE study_materials RENAME COLUMN owner_google_sub TO owner_id',
      );
      await old.customStatement('PRAGMA user_version = 6');
    } finally {
      await old.close();
    }
    final migrated = AppDatabase(NativeDatabase(file));
    addTearDown(migrated.close);
    final migratedStore = DriftMaterialStore(migrated);
    final library = MaterialActions(
      migratedStore,
      RpcMaterialServer(server),
      DriveClient(MockClient((_) async => http.Response('', 403)), auth),
      (_) async {},
    );
    final foreign = await migratedStore.add('Outro', sample);
    await migratedStore.pending(foreign, 'other-google', _file);
    await migratedStore.moved(foreign, _file);
    expect((await migratedStore.get(id)).owner, isNull);
    final visible = await library.watch().first;
    expect(visible.single.id, id);
    expect(visible.single.driveId, _file);
  });

  test('mesmo Google reencontra o PDF com outro UUID da conta', () async {
    final id = await add();
    expect(await actions.move.run(transfer(id)), isA<ActionSuccess>());
    server.socialUserId = 'new-uuid';
    expect((await actions.watch().first).single.id, id);
    expect(await actions.open.run(id), isA<ActionSuccess>());
    auth.ownerId = 'another-google';
    expect(await actions.watch().first, isEmpty);
    expect(await actions.open.run(id), isA<ActionFailure>());
  });

  test('ID pendente na lixeira é substituído preservando o PDF', () async {
    final id = await add();
    await store.pending(id, auth.ownerId, _file);
    generated = 1;
    pendingTrashed = true;
    expect(await actions.move.run(transfer(id)), isA<ActionSuccess>());
    expect((await store.get(id)).driveId, 'replacement_id');
    expect(generated, 2);
  });

  testWidgets('amizade só é removida depois que o Drive revoga o link', (
    tester,
  ) async {
    final id = await tester.runAsync(add);
    await tester.runAsync(() async {
      expect(
        await actions.share.run((transfer: transfer(id!), friends: {'a'})),
        isA<ActionSuccess>(),
      );
    });
    denyRevocation = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [materialActionsProvider.overrideWithValue(actions)],
        child: MaterialApp(
          home: FriendsScreen(Social(_Friends(order), 'owner')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> remove() async {
      await tester.scrollUntilVisible(
        find.text('Remover'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Remover'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Confirmar'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
    }

    await remove();
    expect(order, ['revoke']);
    expect(link, isTrue);
    expect(find.textContaining('negou o acesso'), findsWidgets);
    denyRevocation = false;
    await remove();
    expect(order, ['revoke', 'revoke', 'remove_friend']);
    expect(link, isFalse);
  });

  test('PDF local abre, renomeia, é preservado após falha de envio e pode ir ao Drive', () async {
    final id = await add();
    expect(auth.connected, isFalse);
    expect(
      (await actions.open.run(id) as ActionSuccess<Uint8List>).value,
      sample,
    );
    expect(
      await actions.rename.run((id: id, title: 'Revisão')),
      isA<ActionSuccess>(),
    );
    full = true;
    expect(await actions.move.run(transfer(id)), isA<ActionFailure>());
    expect(await store.pdf(id), sample);
    expect((await store.get(id)).pendingId, _file);
    expect(
      await actions.rename.run((id: id, title: 'Segunda revisão')),
      isA<ActionSuccess>(),
    );
    full = false;
    expect(await actions.move.run(transfer(id)), isA<ActionSuccess>());
    expect(await store.pdf(id), isNull);
    expect((await store.get(id)).title, 'Segunda revisão');
    expect(driveName, 'Segunda revisão.pdf');
    expect(
      (await actions.open.run(id) as ActionSuccess<Uint8List>).value,
      sample,
    );
    await actions.remove.run((id: id, fromDrive: true));
    expect(trashed, isTrue);
    expect(await actions.watch().first, isEmpty);
  });

  test(
    'permissão negada reverte o link e revogar o último amigo fecha o Drive',
    () async {
      final id = await add();
      server.denyShare = true;
      expect(
        await actions.share.run((transfer: transfer(id), friends: {'a'})),
        isA<ActionFailure>(),
      );
      expect(link, isFalse);
      expect((await store.get(id)).linkManaged, isFalse);
      server.denyShare = false;
      expect(
        await actions.share.run((transfer: transfer(id), friends: {'a', 'b'})),
        isA<ActionSuccess>(),
      );
      expect(await actions.recipients(id), {'a', 'b'});
      expect(link, isTrue);
      expect(
        await actions.unshare.run((id: id, friend: 'a')),
        isA<ActionSuccess>(),
      );
      expect(server.friends, {'b'});
      expect(link, isTrue);
      expect(
        await actions.unshare.run((id: id, friend: 'a')),
        isA<ActionSuccess>(),
      );
      expect(link, isTrue);
      expect(
        await actions.unshare.run((id: id, friend: 'b')),
        isA<ActionSuccess>(),
      );
      expect(link, isFalse);
      expect(server.friends, isEmpty);
    },
  );

  test(
    'manter no Drive fecha o link e remove só o registro da biblioteca',
    () async {
      final id = await add();
      expect(
        await actions.share.run((transfer: transfer(id), friends: {'a'})),
        isA<ActionSuccess>(),
      );
      expect(link, isTrue);
      expect(
        await actions.remove.run((id: id, fromDrive: false)),
        isA<ActionSuccess>(),
      );
      expect(trashed, isFalse);
      expect(link, isFalse);
      expect(server.friends, isEmpty);
      expect(await actions.watch().first, isEmpty);
    },
  );

  test(
    'recusa PDF inválido e não baixa depois de revogação no servidor',
    () async {
      expect(
        await actions.add.run((title: 'HTML', bytes: Uint8List(10))),
        isA<ActionFailure>(),
      );
      expect(await actions.watch().first, isEmpty);
      final item = (await actions.received()).single;
      expect(await actions.openShared.run(item), isA<ActionSuccess>());
      rejectPdf = true;
      expect(await actions.openShared.run(item), isA<ActionFailure>());
      rejectPdf = false;
      download = '%PDF-curto?';
      expect(await actions.openShared.run(item), isA<ActionFailure>());
      download = '<html>1234';
      expect(await actions.openShared.run(item), isA<ActionFailure>());
      downloadStatus = 404;
      final removed = await actions.openShared.run(item);
      expect(
        removed,
        isA<ActionFailure<Uint8List>>().having(
          (result) => (result.error as RuleError).message,
          'aviso',
          contains('apagado do Drive'),
        ),
      );
      server.received = false;
      expect(await actions.openShared.run(item), isA<ActionFailure>());
      expect(downloads, 5);
    },
  );

  test(
    'exclusão exige confirmação e mantém preferências e PDFs locais',
    () async {
      final id = await add();
      await db.saveSetting('study', 'progresso');
      final delete = deleteAccountAction(server, actions);
      expect(await delete.run(false), isA<ActionFailure>());
      expect(server.calls, isEmpty);
      expect(await delete.run(true), isA<ActionSuccess>());
      expect(server.calls.last, 'delete_account');
      expect(await db.readSetting('study'), 'progresso');
      expect(await store.pdf(id), sample);
    },
  );

  test(
    'remover amizade preserva o link para os demais destinatários',
    () async {
      final id = await add();
      expect(
        await actions.share.run((transfer: transfer(id), friends: {'a', 'b'})),
        isA<ActionSuccess>(),
      );
      expect(
        await actions.removeFriend.run((
          friend: 'a',
          remove: () async {
            expect(server.friends, {'b'});
            expect(link, isTrue);
            order.add('remove_friend');
          },
        )),
        isA<ActionSuccess>(),
      );
      expect(order, ['remove_friend']);
    },
  );

  for (final revoked in [true, false]) {
    test(
      'exclusão tenta fechar o link, revogação bem-sucedida: $revoked',
      () async {
        final id = await add();
        expect(
          await actions.share.run((transfer: transfer(id), friends: {'a'})),
          isA<ActionSuccess>(),
        );
        denyRevocation = !revoked;
        final result = await deleteAccountAction(server, actions).run(true);
        expect(order, ['revoke']);
        expect(link, !revoked);
        if (revoked) {
          expect(result, isA<ActionSuccess>());
          expect(server.calls.last, 'delete_account');
        } else {
          expect(result, isA<ActionFailure<bool>>());
          expect(server.calls, isNot(contains('delete_account')));
          expect(
            await deleteAccountAction(
              server,
              actions,
              allowPublicLinks: true,
            ).run(true),
            isA<ActionSuccess>(),
          );
        }
      },
    );
  }
}
