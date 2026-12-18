import 'dart:async';
import 'dart:typed_data';

import 'package:efetivei/core/drive/drive_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const owner = 'owner';
const file = '0123456789abcd';
const uploadLocation =
    'https://www.googleapis.com/upload/drive/v3/files?upload_id=test';

class _Authorization implements DriveAuthorization {
  final rejectedTokens = <String>[];
  bool renew = true;
  @override
  String get ownerId => owner;
  @override
  bool get connected => true;
  @override
  Future<void> connect() async {}
  @override
  Future<void> disconnect() async {}
  @override
  Future<String> token({String? rejected}) async {
    if (rejected == null) return 'old';
    rejectedTokens.add(rejected);
    if (!renew) throw const DriveFailure(DriveIssue.expired);
    return 'new';
  }
}

void main() {
  for (final resume in [false, true]) {
    test('308 com todos os bytes confirma o upload ($resume)', () async {
      final client = DriveClient(
        MockClient((request) async {
          if (request.method == 'POST') {
            return http.Response(
              '',
              200,
              headers: {'location': uploadLocation},
            );
          }
          if (request.method == 'GET') {
            return http.Response('{"size":"10","trashed":false}', 200);
          }
          if (resume && request.headers['content-range'] != 'bytes */10') {
            throw http.ClientException('offline');
          }
          return http.Response('', 308, headers: {'range': 'bytes=0-9'});
        }),
        _Authorization(),
      );
      final upload = DriveUpload();
      final progress = <double>[];
      Future<void> send() => client.upload(
        owner: owner,
        id: file,
        name: 'PDF',
        bytes: Uint8List(10),
        upload: upload,
        cancel: UploadCancellation(),
        progress: progress.add,
        parent: 'folder',
      );
      if (resume) {
        await expectLater(send(), throwsA(_issue(DriveIssue.network)));
      }
      await send();
      expect(progress.last, 1);
    });
  }

  test('repete uma chamada com token renovado após 401', () async {
    final auth = _Authorization();
    final client = DriveClient(
      MockClient((request) async {
        final token = request.headers['authorization'];
        expect(request.url.path, '/drive/v3/files/generateIds');
        if (token == 'Bearer old') return http.Response('', 401);
        expect(token, 'Bearer new');
        return http.Response('{"ids":["$file"]}', 200);
      }),
      auth,
    );
    expect(await client.newFileId(owner), file);
    expect(auth.rejectedTokens, ['old']);

    auth.renew = false;
    await expectLater(
      client.newFileId(owner),
      throwsA(_issue(DriveIssue.expired)),
    );
  });

  test('retoma pelas posições confirmadas após queda no envio', () async {
    final actions = <String>[];
    final bytes = Uint8List(512 * 1024 + 31);
    final client = DriveClient(
      MockClient((request) async {
        final range = request.headers['content-range'];
        actions.add(range ?? request.method);
        if (request.method == 'POST') {
          expect(request.headers['x-upload-content-type'], 'application/pdf');
          return http.Response('', 200, headers: {'location': uploadLocation});
        }
        if (range == 'bytes 0-524287/524319') {
          expect(request.bodyBytes.length, 524288);
          return http.Response('', 308, headers: {'range': 'bytes=0-524287'});
        }
        if (range == 'bytes */524319') {
          return http.Response('', 308, headers: {'range': 'bytes=0-524287'});
        }
        expect(range, 'bytes 524288-524318/524319');
        expect(request.bodyBytes.length, 31);
        if (!actions.contains('bytes */524319')) {
          throw http.ClientException('offline');
        }
        return http.Response('{"id":"$file"}', 200);
      }),
      _Authorization(),
    );
    final upload = DriveUpload();
    final progress = <double>[];
    Future<void> send() => client.upload(
      owner: owner,
      id: file,
      name: 'Resumo.pdf',
      bytes: bytes,
      upload: upload,
      cancel: UploadCancellation(),
      progress: progress.add,
      parent: 'folder',
    );
    await expectLater(send(), throwsA(_issue(DriveIssue.network)));
    await send();
    expect(actions, [
      'POST',
      'bytes 0-524287/524319',
      'bytes 524288-524318/524319',
      'bytes */524319',
      'bytes 524288-524318/524319',
    ]);
    expect(progress.first, 0);
    expect(progress.last, 1);
  });

  test('distingue armazenamento cheio, acesso negado e cancelamento', () async {
    var requests = 0;
    var body = '{"error":{"errors":[{"reason":"storageQuotaExceeded"}]}}';
    final client = DriveClient(
      MockClient((_) async {
        requests++;
        return http.Response(body, 403);
      }),
      _Authorization(),
    );
    final signal = UploadCancellation();
    Future<void> upload() => client.upload(
      owner: owner,
      id: file,
      name: 'PDF',
      bytes: Uint8List(10),
      upload: DriveUpload(),
      cancel: signal,
      progress: (_) {},
      parent: 'folder',
    );
    await expectLater(upload(), throwsA(_issue(DriveIssue.quota)));
    body = '{"error":{"errors":[{"reason":"insufficientFilePermissions"}]}}';
    await expectLater(upload(), throwsA(_issue(DriveIssue.denied)));
    signal.cancel();
    await expectLater(upload(), throwsA(_issue(DriveIssue.canceled)));
    expect(requests, 2);
  });

  test('cancelar interrompe a requisição da parte em andamento', () async {
    final sendingChunk = Completer<void>();
    final client = DriveClient(
      MockClient.streaming((request, body) async {
        if (request.method == 'POST') {
          return http.StreamedResponse(
            const Stream.empty(),
            200,
            headers: {'location': uploadLocation},
          );
        }
        expect(request.method, 'PUT');
        expect(await body.toBytes(), hasLength(10));
        sendingChunk.complete();
        await (request as http.AbortableRequest).abortTrigger!;
        throw http.RequestAbortedException(request.url);
      }),
      _Authorization(),
    );
    final signal = UploadCancellation();
    final progress = <double>[];
    final sending = client.upload(
      owner: owner,
      id: file,
      name: 'PDF',
      bytes: Uint8List(10),
      upload: DriveUpload(),
      cancel: signal,
      progress: progress.add,
      parent: 'folder',
    );
    final result = expectLater(sending, throwsA(_issue(DriveIssue.canceled)));
    await sendingChunk.future;
    signal.cancel();
    await result;
    expect(progress, [0.0]);
  });

  test(
    'link público não envia autorização e falha com acesso revogado',
    () async {
      final client = DriveClient(
        MockClient((request) async {
          expect(request.url.host, 'drive.usercontent.google.com');
          expect(request.url.queryParameters['id'], file);
          expect(request.headers['authorization'], isNull);
          return http.Response('', 403);
        }),
        _Authorization(),
      );
      final link = Uri.parse('https://drive.google.com/file/d/$file/view');
      await expectLater(
        client.downloadShared(link, 100),
        throwsA(_issue(DriveIssue.missing)),
      );
      await expectLater(
        client.downloadShared(
          Uri.parse('https://other.example/file/d/$file/view'),
          100,
        ),
        throwsA(_issue(DriveIssue.missing)),
      );
    },
  );
}

Matcher _issue(DriveIssue issue) =>
    isA<DriveFailure>().having((e) => e.issue, 'issue', issue);
