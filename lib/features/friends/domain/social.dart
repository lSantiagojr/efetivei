import '../../../core/actions/actions.dart';

typedef Json = Map<String, dynamic>;
List<Json> rows(Object? value) => (value as List? ?? []).cast<Json>();

class SocialError implements Exception {
  const SocialError(this.message, {this.rejected = false});
  final String message;
  final bool rejected;
  @override
  String toString() => message;
}

abstract interface class SocialServer {
  String? get user;
  Stream<String?> get changes;
  Future<Object?> request(String rpc, Json args);
  Stream<int> watch(String room);
}

class Social {
  Social(this.server, this.user) {
    for (final name in const [
      'my_friend_code',
      'list_friends',
      'request_friend',
      'answer_friend',
      'remove_friend',
      'create_room',
      'my_rooms',
      'join_room',
      'start_room',
      'invite_to_room',
      'room_state',
      'heartbeat',
      'advance_room',
      'add_questions',
      'answer_question',
      'room_results',
      'submit_exam',
      'leave_room',
      'end_room',
      'close_room',
      'start_essay',
    ]) {
      _actions.register(
        AppAction<Json, Object>(
          name: 'social.$name',
          validate: (_) => const [],
          execute: (args) async {
            try {
              if (server.user != user) {
                throw const SocialError('Entre com sua conta Google.');
              }
              final result = await server
                  .request(name, args)
                  .timeout(const Duration(seconds: 10));
              if (server.user != user) {
                throw const SocialError('A conta mudou.');
              }
              if (result case {'message': final String code}) {
                throw rpcError(code);
              }
              return ActionSuccess(result ?? const <String, dynamic>{});
            } on SocialError catch (e) {
              return ActionFailure(
                RuleError(
                  code: e.rejected ? 'rejected' : 'social',
                  message: e.message,
                ),
              );
            } on Exception {
              return const ActionFailure(
                RuleError(code: 'offline', message: offline),
              );
            }
          },
        ),
      );
    }
  }
  static const offline = 'Sem conexão. Confira a rede e tente novamente.';
  final SocialServer server;
  final String user;
  final _actions = ActionRegistry();
  Future<Object> call(String name, [Json args = const {}]) async {
    final result = await _actions.run('social.$name', args);
    if (result case ActionSuccess(:final value)) {
      return value as Object;
    }
    if (result case ActionFailure(error: final RuleError error)) {
      throw SocialError(error.message, rejected: error.code == 'rejected');
    }
    throw const SocialError('Não foi possível concluir. Tente de novo.');
  }

  Future<Json> send(String name, [Json args = const {}]) async =>
      await call(name, args) as Json;
  Future<List<Json>> friends() async => rows(await call('list_friends'));
  Future<List<Json>> rooms() async => rows(await call('my_rooms'));
}

SocialError rpcError(String code, {bool rejected = true}) =>
    SocialError(switch (code) {
      'limite_tentativas' => 'Limite de tentativas atingido. Tente mais tarde.',
      'sala_cheia' => 'A sala já tem 10 participantes.',
      'sala_indisponivel' => 'Sala indisponível. Confira o código.',
      'limite_salas' => 'Encerre uma das suas salas antes de criar outra.',
      _ => 'Não foi possível concluir. Confira os dados e tente novamente.',
    }, rejected: rejected);
