import 'dart:typed_data';

import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';
import 'material.dart';

typedef MaterialTransfer = ({
  String id,
  UploadCancellation cancel,
  void Function(double) progress,
});

class MaterialActions {
  MaterialActions(this._store, this._server, this._drive, this._inspect);
  final MaterialStore _store;
  final MaterialServer _server;
  final DriveClient _drive;
  final Future<void> Function(Uint8List) _inspect;
  final _uploads = <String, DriveUpload>{};
  bool _writing = false;

  static const maxSize = 20 * 1024 * 1024;
  static const maxTitle = 120;
  static const publicLinks = 'public_links';
  DriveAuthorization get authorization => _drive.authorization;
  String? get ownerId => authorization.ownerId;
  Stream<List<StudyMaterial>> watch() => _store.watch().map(
    (items) => [
      for (final item in items)
        if (item.driveId == null || item.owner == null || item.owner == ownerId)
          item,
    ],
  );
  Future<StudyMaterial> item(String id) => _store.get(id);
  Future<List<SharedMaterial>> received() => _server.received();
  Future<Set<String>> recipients(String id) async =>
      (await _server.sent())[id]?.friends ?? {};

  AppAction<P, R> _action<P, R>(
    String name,
    Future<R> Function(P) run, {
    bool writes = true,
  }) => AppAction(
    name: 'materials.$name',
    validate: (_) => const [],
    execute: (value) async {
      if (writes && _writing) {
        return const ActionFailure(
          RuleError(code: 'busy', message: 'Aguarde a operação em andamento.'),
        );
      }
      if (writes) _writing = true;
      try {
        return ActionSuccess(await run(value));
      } on Exception catch (error) {
        return ActionFailure(
          RuleError(
            code: error is _PublicLinks ? publicLinks : 'material',
            message: materialMessage(error),
          ),
        );
      } finally {
        if (writes) _writing = false;
      }
    },
  );

  String _owner(StudyMaterial item) {
    final current = ownerId;
    if (current == null && item.owner == null) {
      throw const MaterialProblem(
        'Entre com o Google em Minha conta para usar o Drive.',
      );
    }
    if (current == null || (item.owner != null && item.owner != current)) {
      throw const MaterialProblem(
        'Entre com a conta Google que enviou este PDF.',
      );
    }
    return current;
  }

  String _title(String value) {
    final title = value.trim();
    if (title.isEmpty || title.runes.length > maxTitle) {
      throw const MaterialProblem('Digite um título de até 120 caracteres.');
    }
    return title;
  }

  Future<Uint8List> _validate(Uint8List bytes, {int? expected}) async {
    if (bytes.length > maxSize) {
      throw const MaterialProblem('Escolha um PDF de até 20 MB.');
    }
    if (bytes.length < 5 ||
        (expected != null && bytes.length != expected) ||
        bytes[0] != 37 ||
        bytes[1] != 80 ||
        bytes[2] != 68 ||
        bytes[3] != 70 ||
        bytes[4] != 45) {
      throw const FormatException();
    }
    await _inspect(bytes);
    return bytes;
  }

  late final add = _action('add', (
    ({String title, Uint8List bytes}) input,
  ) async {
    return _store.add(_title(input.title), await _validate(input.bytes));
  });

  late final move = _action('move', (MaterialTransfer input) async {
    return _move(await _store.get(input.id), input);
  });

  Future<StudyMaterial> _move(
    StudyMaterial item,
    MaterialTransfer input,
  ) async {
    final owner = _owner(item);
    if (item.driveId != null) return item;
    if (!authorization.connected) await authorization.connect();
    input.cancel.check();
    final bytes = await _store.pdf(item.id);
    if (bytes == null) {
      throw const MaterialProblem('A cópia deste PDF não está disponível.');
    }
    Future<String> newId() async {
      input.cancel.check();
      final id = await _drive.newFileId(owner);
      await _store.pending(item.id, owner, id);
      return id;
    }

    Future<void> upload(String id) => _drive.upload(
      owner: owner,
      id: id,
      name: '${item.title}.pdf',
      bytes: bytes,
      upload: _uploads.putIfAbsent(id, DriveUpload.new),
      cancel: input.cancel,
      progress: input.progress,
    );
    var id = item.pendingId ?? await newId();
    try {
      await upload(id);
    } on DriveFailure catch (error) {
      if (error.issue != DriveIssue.trashed) rethrow;
      _uploads.remove(id);
      await _store.pending(item.id, owner, null);
      id = await newId();
      await upload(id);
    }
    if (item.pendingId == id) {
      // O arquivo pode ter sido criado antes de uma troca de título local.
      await _drive.rename(owner, id, '${item.title}.pdf');
    }
    await _store.moved(item.id, id);
    _uploads.remove(id);
    return _store.get(item.id);
  }

  late final open = _action('open', (String id) async {
    final item = await _store.get(id);
    final driveId = item.driveId;
    final Uint8List? bytes;
    if (driveId == null) {
      bytes = await _store.pdf(id);
    } else {
      final owner = _owner(item);
      if (!authorization.connected) await authorization.connect();
      bytes = await _drive.downloadOwned(owner, driveId, maxSize);
    }
    if (bytes == null) throw const FormatException();
    return _validate(bytes);
  }, writes: false);

  late final openShared = _action('open_shared', (SharedMaterial entry) async {
    final list = await _server.received();
    for (final item in list) {
      if (item.id != entry.id) continue;
      if (item.size < 5 || item.size > maxSize) throw const FormatException();
      return _validate(
        await _drive.downloadShared(item.link, item.size),
        expected: item.size,
      );
    }
    throw const DriveFailure(DriveIssue.missing);
  }, writes: false);

  late final rename = _action('rename', (
    ({String id, String title}) input,
  ) async {
    final title = _title(input.title);
    final item = await _store.get(input.id);
    final file = item.driveId;
    if (file != null) {
      final owner = _owner(item);
      if (!authorization.connected) await authorization.connect();
      await _drive.rename(owner, file, '$title.pdf');
      if (item.linkManaged) {
        final friends = await recipients(item.id);
        if (friends.isNotEmpty) {
          await _server.share(
            StudyMaterial(
              id: item.id,
              title: title,
              size: item.size,
              driveId: file,
            ),
            friends,
          );
        }
      }
    }
    await _store.rename(item.id, title);
    return true;
  });

  late final share = _action('share', (
    ({MaterialTransfer transfer, Set<String> friends}) input,
  ) async {
    if (input.friends.isEmpty) {
      throw const MaterialProblem('Escolha pelo menos um amigo.');
    }
    final item = await _move(
      await _store.get(input.transfer.id),
      input.transfer,
    );
    final owner = _owner(item);
    if (!authorization.connected) await authorization.connect();
    final before = await recipients(item.id);
    final friends = {...before, ...input.friends};
    input.transfer.cancel.check();
    await _store.manageLink(item.id, true);
    try {
      await _drive.allowLink(owner, item.driveId!);
      await _server.share(item, friends);
    } on Exception {
      if (before.isEmpty && ownerId == owner) {
        // Se a gravação foi confirmada em outra requisição, preserva o acesso.
        // Se o estado é incerto, mantém a opção de revogar na ficha do PDF.
        try {
          if ((await recipients(item.id)).isEmpty) {
            await _drive.revokeLink(owner, item.driveId!);
            await _store.manageLink(item.id, false);
          }
        } on Exception {
          throw const MaterialProblem(
            'Confira o acesso pelo link antes de tentar novamente.',
          );
        }
      }
      rethrow;
    }
    return true;
  });

  Future<void> _revoke(StudyMaterial item) async {
    final owner = _owner(item);
    if (!authorization.connected) await authorization.connect();
    await _drive.revokeLink(owner, item.driveId!);
  }

  void _checkOwner(String? owner) {
    if (owner == null || ownerId != owner) {
      throw const MaterialProblem('A conta mudou. Tente novamente.');
    }
  }

  Future<void> _revokeKnownFile(String owner, String file) async {
    _checkOwner(owner);
    if (!authorization.connected) await authorization.connect();
    await _drive.revokeLink(owner, file, missingOk: false);
  }

  late final removeFriend = _action('remove_friend_shares', (
    ({String friend, Future<void> Function() remove}) input,
  ) async {
    final owner = ownerId;
    _checkOwner(owner);
    final sent = await _server.sent();
    for (final MapEntry(:key, :value) in sent.entries) {
      if (!value.friends.contains(input.friend)) continue;
      _checkOwner(owner);
      if (value.friends.length == 1) {
        await _revokeKnownFile(owner!, value.driveId);
        _checkOwner(owner);
        await _server.remove(key);
        await _store.manageLink(key, false);
      } else {
        await _server.unshare(key, input.friend);
      }
    }
    _checkOwner(owner);
    await input.remove();
    return true;
  });

  late final deleteAccount = _action('revoke_for_account_deletion', (
    ({bool allowPublicLinks, Future<void> Function() delete}) input,
  ) async {
    final owner = ownerId;
    _checkOwner(owner);
    if (!input.allowPublicLinks) await _revokeAccountLinks(owner!);
    _checkOwner(owner);
    await input.delete();
    return true;
  });

  Future<void> _revokeAccountLinks(String owner) async {
    final files = <String, Set<String>>{};
    var failed = false;
    try {
      final sent = await _server.sent();
      for (final item in sent.values) {
        files.putIfAbsent(item.driveId, () => {});
      }
    } on Exception {
      failed = true;
    }
    try {
      for (final item in await _store.watch().first) {
        if (item.owner == owner && item.linkManaged && item.driveId != null) {
          files.putIfAbsent(item.driveId!, () => {}).add(item.id);
        }
      }
    } on Exception {
      failed = true;
    }
    for (final MapEntry(:key, :value) in files.entries) {
      try {
        await _revokeKnownFile(owner, key);
        for (final id in value) {
          await _store.manageLink(id, false);
        }
      } on Exception {
        failed = true;
      }
    }
    if (failed) throw const _PublicLinks();
  }

  late final unshare = _action('unshare', (
    ({String id, String? friend}) input,
  ) async {
    final item = await _store.get(input.id);
    _owner(item);
    final friends = await recipients(item.id);
    final friend = input.friend;
    if (friend != null && !friends.contains(friend)) return true;
    if (friend == null || friends.length <= 1) {
      await _revoke(item);
      await _server.remove(item.id);
      await _store.manageLink(item.id, false);
    } else {
      await _server.unshare(item.id, friend);
    }
    return true;
  });

  late final remove = _action('remove', (
    ({String id, bool fromDrive}) input,
  ) async {
    final item = await _store.get(input.id);
    if (item.driveId != null && item.linkManaged) {
      await _revoke(item);
      await _server.remove(item.id);
    }
    final id = item.driveId ?? item.pendingId;
    if (id != null && input.fromDrive) {
      final owner = _owner(item);
      if (!authorization.connected) await authorization.connect();
      await _drive.trash(owner, id);
    }
    if (id != null) _uploads.remove(id);
    await _store.remove(item.id);
    return true;
  });
}

class _PublicLinks extends MaterialProblem {
  const _PublicLinks()
    : super(
        'Não foi possível confirmar a revogação de todos os links públicos.',
      );
}

String materialMessage(Object error) => switch (error) {
  MaterialProblem(:final message) => message,
  FormatException() =>
    'Este PDF é inválido, está incompleto ou ultrapassa 20 MB.',
  DriveFailure(:final issue) => switch (issue) {
    DriveIssue.unavailable => 'O Drive não está disponível neste aparelho. Você pode guardar o PDF só neste celular.',
    DriveIssue.expired =>
      'A conexão com o Drive expirou. Conecte novamente e tente de novo.',
    DriveIssue.quota =>
      'Seu Drive está sem espaço. Libere espaço e tente novamente.',
    DriveIssue.denied =>
      'O Google negou o acesso ao Drive. Confira a conta e as permissões.',
    DriveIssue.missing =>
      'O link perdeu o acesso ou o PDF foi apagado do Drive.',
    DriveIssue.trashed => 'O PDF foi movido para a lixeira do Drive.',
    DriveIssue.network =>
      'Não foi possível acessar o Drive. Confira a conexão e tente novamente.',
    DriveIssue.canceled => 'Envio cancelado. Você pode tentar de novo.',
  },
  _ => 'Não foi possível concluir. Confira a conexão e tente novamente.',
};
