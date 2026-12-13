import 'dart:convert';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/edital/domain/notice.dart';
import 'package:efetivei/features/edital/data/notice_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Remote extends NoticeService {
  bool online = false;
  final sent = <Json>[];
  @override
  Future<void> send(Json report) async {
    if (!online) throw const FormatException();
    sent.add(report);
  }
}

void main() {
  const valid = {
    'formato': noticeFormat,
    'ehEdital': true,
    'orgao': 'Órgão',
    'banca': 'FGV',
    'cargos': [
      {'nome': 'Analista'},
    ],
  };
  test('texto, sinais e conferência literal', () {
    final text = normalizePages([
      '  EDITAL  de concurso público',
      'inscrições  orgao Analista',
    ]);
    expect(looksLikeNotice(text), true);
    expect(looksLikeNotice('banca organizadora edital'), false);
    final n = Notice.parse('Resposta: ${jsonEncode(valid)}', text);
    expect(n.check(n.agency), false);
    expect(n.check(n.roles.single.name), false);
    expect(n.check(n.board), true);
    expect(validHash(n.hash), true);
  });
  test('recusa entradas inválidas', () {
    for (final value in [
      '<script>',
      42,
      {},
      {...valid, 'ehEdital': false},
      {
        ...valid,
        'cargos': [true],
      },
      {...valid, 'formato': 'outra'},
    ]) {
      expect(() => Notice.parse(value, ''), throwsFormatException);
    }
  });
  test('resposta do assistente exige o nonce do pedido atual', () {
    const request = AssistantRequest('pedido-atual');
    final hash = digest('PDF atual');
    expect(request.prompt, contains('"pedido":"pedido-atual"'));
    expect(
      () => request.parse(request.prompt, '', hash: hash),
      throwsFormatException,
    );
    for (final response in [
      valid,
      {...valid, 'pedido': 'outro-pedido'},
    ]) {
      expect(
        () => request.parse(jsonEncode(response), '', hash: hash),
        throwsFormatException,
      );
    }
    final result = request.parse(
      '```json\n${jsonEncode({...valid, 'pedido': request.nonce})}\n```',
      '',
      hash: hash,
    );
    expect(result.hash, hash);
    expect(result.roles.single.name, 'Analista');
  });
  test(
    'análise cria a sessão só ao chamar e reusa o JWT nos cabeçalhos',
    () async {
      const url = 'https://edital.invalid';
      const key = 'sb_publishable_teste';
      const token = 'token-da-sessao';
      const text = 'Edital público';
      final hash = digest(text);
      var signups = 0;
      var calls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/auth/v1/signup') {
          signups++;
          return http.Response(
            jsonEncode({
              'access_token': token,
              'token_type': 'bearer',
              'refresh_token': 'atualizacao-teste',
              'user': {'id': 'usuario-teste', 'is_anonymous': true},
            }),
            200,
          );
        }
        calls++;
        expect(request.url.path, '/functions/v1/ler-edital');
        expect(request.headers['apikey'], key);
        expect(request.headers['authorization'], 'Bearer $token');
        expect(jsonDecode(utf8.decode(request.bodyBytes)), {
          'hash': hash,
          'texto': text,
        });
        return http.Response('{"erro":"limite"}', 200);
      });
      final auth = GoTrueClient(
        url: '$url/auth/v1',
        httpClient: client,
        autoRefreshToken: false,
      );
      addTearDown(auth.dispose);
      final service = NoticeService(url: url, publishableKey: key, auth: auth);
      expect(signups, 0);
      await http.runWithClient(() async {
        await Future.wait([
          service.analyze(hash, text),
          service.analyze(hash, text),
        ]);
        expect(auth.currentSession?.accessToken, token);
        expect(await service.analyze(hash, text), {'erro': 'limite'});
      }, () => client);
      expect(signups, 1);
      expect(calls, 3);
    },
  );
  test('limita tamanhos, descarta marcação e tipos errados', () {
    final m = {
      'nome': 'Português',
      'topicos': List.filled(90, 'Crase'),
      'questoes': true,
    };
    final role = {
      'nome': '<script>alert()</script>',
      'redacao': 'true',
      'materias': List.filled(41, m),
    };
    final n = Notice.parse({
      ...valid,
      'orgao': 'Ab ' * 100000,
      'ano': false,
      'banca': '<b>FGV</b>',
      'dataProva': '2026-02-30',
      'cargos': List.filled(31, role),
    }, '');
    expect(n.agency!.length, lessThanOrEqualTo(200));
    expect([
      n.year,
      n.board,
      n.date,
      n.roles.first.name,
      n.roles.first.essay,
      n.roles.first.subjects.first.questions,
    ], everyElement(isNull));
    expect(n.roles.length, 30);
    expect(n.roles.first.subjects.length, 40);
    expect(n.roles.first.subjects.first.topics.length, 80);
  });
  test('reporte validado com reenvio offline', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final remote = _Remote();
    final registry = ActionRegistry();
    NoticeActions(db, remote).register(registry);
    Future<ActionResult<Object?>> report(String comment) => registry.run(
      'edital.report',
      (hash: digest('texto'), fields: ['Banca'], comment: comment),
    );
    expect(await report('a' * 501), isA<ActionFailure>());
    expect(await report('Errada'), isA<ActionSuccess>());
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(remote.sent, isEmpty);
    remote.online = true;
    await registry.run('edital.flush', true);
    await registry.run('edital.flush', true);
    expect(remote.sent.single['comentario'], 'Errada');
  });
}
