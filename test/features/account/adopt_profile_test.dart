import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/account/domain/account.dart';
import 'package:efetivei/features/study/domain/google_profile.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:flutter_test/flutter_test.dart';

class _Account implements Account {
  _Account({this.email, this.name, this.photoUrl});
  @override
  String? email, name, photoUrl;
  @override
  bool get googleEnabled => true;
  @override
  bool get codeEnabled => false;
  @override
  Stream<String?> get changes => const Stream.empty();
  @override
  Future<void> submit(LoginRequest r) async {}
}

Session _session() => Session(ActionRegistry(), DateTime.now, Random(1), () {});

final _photo = Uint8List.fromList([1, 2, 3]);
Future<Uint8List?> _fake(String _) async => _photo;

void main() {
  test('BUG-020: profile edits during download are preserved', () async {
    final s = _session();
    final a = _Account(email: 'a@x.com', name: 'Ana', photoUrl: 'https://f/a');
    final pending = Completer<Uint8List?>();
    final adoption = adoptAccountProfile(s, a, download: (_) => pending.future);
    s.profile('Meu nome', Uint8List.fromList([9]));
    pending.complete(_photo);
    expect(await adoption, isFalse);
    expect(s.name, 'Meu nome');
    expect(s.avatar, [9]);
  });

  test('BUG-020: name edited during download does not block photo', () async {
    final s = _session();
    final a = _Account(email: 'a@x.com', name: 'Ana', photoUrl: 'https://f/a');
    final pending = Completer<Uint8List?>();
    final adoption = adoptAccountProfile(s, a, download: (_) => pending.future);
    s.profile('Meu nome', null);
    pending.complete(_photo);
    expect(await adoption, isTrue);
    expect(s.name, 'Meu nome');
    expect(s.avatar, _photo);
  });

  test('preenche nome e foto quando o perfil ainda é o padrão', () async {
    final s = _session();
    final a = _Account(email: 'a@x.com', name: 'Ana', photoUrl: 'https://f/a');
    expect(await adoptAccountProfile(s, a, download: _fake), isTrue);
    expect(s.name, 'Ana');
    expect(s.avatar, _photo);
  });

  test('não sobrescreve o que o usuário escolheu', () async {
    final s = _session()..profile('Meu nome', Uint8List.fromList([9]));
    final a = _Account(email: 'a@x.com', name: 'Ana', photoUrl: 'https://f/a');
    expect(await adoptAccountProfile(s, a, download: _fake), isFalse);
    expect(s.name, 'Meu nome');
    expect(s.avatar, [9]);
  });

  test('com force usa os dados da conta', () async {
    final s = _session()..profile('Meu nome', null);
    final a = _Account(email: 'a@x.com', name: 'Ana', photoUrl: 'https://f/a');
    await adoptAccountProfile(s, a, force: true, download: _fake);
    expect(s.name, 'Ana');
    expect(s.avatar, _photo);
  });

  test('sem login não faz nada', () async {
    final s = _session();
    expect(await adoptAccountProfile(s, _Account(name: 'Ana')), isFalse);
    expect(s.hasOwnName, isFalse);
  });

  test('falha ao baixar a foto mantém o nome', () async {
    final s = _session();
    final a = _Account(email: 'a@x.com', name: 'Ana', photoUrl: 'https://f/a');
    await adoptAccountProfile(s, a, download: (_) async => null);
    expect(s.name, 'Ana');
    expect(s.avatar, isNull);
  });
}
