import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/core/drive/drive_client.dart';
import 'package:efetivei/features/account/domain/managed_account.dart';
import 'package:efetivei/features/materials/data/material_server.dart';
import 'package:efetivei/features/materials/data/material_store.dart';
import 'package:efetivei/features/materials/domain/material.dart';
import 'package:efetivei/features/materials/domain/material_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _file = '0123456789abcd';

class _Authorization implements DriveAuthorization {
  @override
  String get ownerId => 'owner';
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
    final mock = MockClient((req) async {
      final path = req.url.path;
      if (req.url.host == 'drive.usercontent.google.com') {
        downloads++;
        return http.Response(download, downloadStatus);
      }
      if (path.endsWith('/permissions/anyone') && req.method == 'DELETE') {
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
        return http.Response('{"ids":["$_file"]}', 200);
      }
      if (path == '/drive/v3/files') {
        return http.Response('{"files":[{"id":"folder"}]}', 200);
      }
      if (req.method == 'POST' && path.startsWith('/upload')) {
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
      final delete = deleteAccountAction(server);
      expect(await delete.run(false), isA<ActionFailure>());
      expect(server.calls, isEmpty);
      expect(await delete.run(true), isA<ActionSuccess>());
      expect(server.calls, ['delete_account']);
      expect(await db.readSetting('study'), 'progresso');
      expect(await store.pdf(id), sample);
    },
  );
}
