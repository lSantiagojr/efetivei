import 'dart:convert';

import 'package:drift/native.dart';
import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/core/db/database.dart';
import 'package:efetivei/features/edital/domain/notice.dart';
import 'package:efetivei/features/edital/data/notice_service.dart';
import 'package:flutter_test/flutter_test.dart';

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
  test('UUID estável e reporte validado com reenvio offline', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final remote = _Remote();
    final registry = ActionRegistry();
    NoticeActions(db, remote).register(registry);
    Future<Object?> device() async =>
        (await registry.run('edital.device', true) as ActionSuccess).value;
    final id = await device();
    expect(id, await device());
    expect(id.toString().length, 36);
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
