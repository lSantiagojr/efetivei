import 'dart:convert';
import 'dart:typed_data';

import 'package:efetivei/core/drive/drive_client.dart';
import 'package:efetivei/features/sync/data/app_data_drive.dart';
import 'package:efetivei/features/sync/domain/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Auth implements AppDataAuthorization {
  @override
  String? get ownerId => 'google_sub';
  @override
  bool get available => true;
  @override
  bool get connected => true;
  @override
  void clear() {}
  @override
  Future<void> connect() async {}
  @override
  Future<void> disconnect() async {}
  @override
  Future<void> restore() async {}
  @override
  Future<String> token({String? rejected}) async => 'fake_token';
}

void main() {
  test(
    'Drive usa appDataFolder, paginação e retoma envio com o mesmo ID',
    () async {
      const id = 'generated_file_id';
      const older = 'existing_file_id';
      final bytes = SyncEngine.encode('google_sub', []);
      final name = SyncEngine.fileName(bytes);
      final auth = _Auth();
      var idRequests = 0, postRequests = 0, chunks = 0;
      String? reservation;
      final client = MockClient((request) async {
        final uri = request.url;
        expect(request.headers['authorization'], 'Bearer fake_token');
        switch ((request.method, uri.path)) {
          case ('GET', '/drive/v3/files'):
            expect(uri.queryParameters['spaces'], 'appDataFolder');
            return http.Response(
              jsonEncode(
                uri.queryParameters['pageToken'] == 'second'
                    ? {
                        'files': [
                          {'id': older, 'name': name},
                        ],
                      }
                    : {'nextPageToken': 'second', 'files': []},
              ),
              200,
            );
          case ('GET', '/drive/v3/files/generateIds'):
            idRequests++;
            expect(uri.queryParameters['space'], 'appDataFolder');
            return http.Response(
              jsonEncode({
                'ids': [id],
              }),
              200,
            );
          case ('POST', '/upload/drive/v3/files'):
            postRequests++;
            expect(uri.queryParameters['uploadType'], 'resumable');
            final metadata = jsonDecode(request.body);
            expect(metadata['parents'], ['appDataFolder']);
            expect(metadata['id'], id);
            expect(metadata['mimeType'], 'application/json');
            return http.Response(
              '',
              200,
              headers: {
                'location': 'https://www.googleapis.com/upload/session',
              },
            );
          case ('PUT', '/upload/session'):
            final range = request.headers['content-range'];
            if (range == 'bytes */${bytes.length}') {
              return http.Response('', 308);
            }
            expect(request.bodyBytes, bytes);
            if (++chunks == 1) throw http.ClientException('queda');
            return http.Response('{}', 201);
          case ('GET', '/drive/v3/files/$older'):
            expect(uri.queryParameters['alt'], 'media');
            return http.Response.bytes(bytes, 200);
          default:
            fail('Requisição inesperada: ${request.method} ${uri.path}');
        }
      });
      addTearDown(client.close);
      final drive = AppDataDrive(
        DriveClient(client, auth),
        auth,
        (_, _, allocate) async => reservation ??= await allocate(),
      );
      final files = await drive.list(drive.owner!);
      expect(files.single, (id: older, name: name));
      expect(await drive.read(drive.owner!, files.single), bytes);
      await expectLater(
        drive.write(drive.owner!, name, Uint8List.fromList(bytes)),
        throwsA(isA<DriveFailure>()),
      );
      await drive.write(drive.owner!, name, bytes);
      expect((idRequests, postRequests, chunks), (1, 1, 2));
    },
  );
}
