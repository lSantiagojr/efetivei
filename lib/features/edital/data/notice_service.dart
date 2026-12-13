import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/actions/actions.dart';
import '../../../core/db/database.dart';
import '../domain/notice.dart';
import '../../goal/domain/text_input.dart';
import 'pdf_reader.dart';

typedef Report = ({String hash, List<String> fields, String comment});
const reportFields = [
  'Órgão',
  'Cargo',
  'Banca',
  'Data',
  'Redação',
  'Duração',
  'Matérias',
  'Tópicos',
];
const _queue = 'edital.queue';
final serviceProvider = Provider((_) => NoticeService());

class NoticeService {
  NoticeService({String url = _url, this._publishableKey = _key, this._auth})
    : _baseUrl = url;

  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  final String _baseUrl, _publishableKey;
  final GoTrueClient? _auth;
  Future<Session?>? _anonymousSignIn;

  Future<Uint8List?> pick() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          mimeTypes: ['application/pdf'],
        ),
      ],
    );
    if (file == null) return null;
    if (await file.length() > 20 * 1024 * 1024) {
      throw const PdfProblem('Escolha um PDF de até 20 MB.');
    }
    return file.readAsBytes();
  }

  Future<List<String>> read(
    Uint8List bytes,
    void Function(int, int) progress,
  ) => readPages(bytes, progress);

  Future<http.Response> _post(String path, Json body, {String? token}) {
    if (_baseUrl.isEmpty || _publishableKey.isEmpty) {
      throw const FormatException();
    }
    return http
        .post(
          Uri.parse('$_baseUrl/$path'),
          headers: {
            'apikey': _publishableKey,
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: utf8.encode(jsonEncode(body)),
        )
        .timeout(const Duration(seconds: 60));
  }

  Future<Session?> _signIn(GoTrueClient auth) async {
    try {
      return (await auth.signInAnonymously()).session;
    } finally {
      _anonymousSignIn = null;
    }
  }

  Future<Object?> analyze(String hash, String text) async {
    if (_baseUrl.isEmpty || _publishableKey.isEmpty) {
      throw const FormatException();
    }
    final GoTrueClient auth;
    try {
      if (_auth case final configured?) {
        auth = configured;
      } else {
        final supabase = Supabase.instance;
        if (!supabase.isInitialized) throw const FormatException();
        auth = supabase.client.auth;
      }
    } on AssertionError {
      throw const FormatException();
    }
    var session =
        auth.currentSession ?? await (_anonymousSignIn ??= _signIn(auth));
    if (session?.isExpired == true) {
      session = (await auth.refreshSession()).session;
    }
    if (session == null) throw const FormatException();
    final response = await _post('functions/v1/ler-edital', {
      'hash': hash,
      'texto': text,
    }, token: session.accessToken);
    if (response.statusCode == 429) return {'erro': 'cota'};
    if (response.statusCode != 200) throw const FormatException();
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<void> send(Json report) async {
    final response = await _post('rest/v1/edital_reportes', report);
    if (response.statusCode != 201) throw const FormatException();
  }
}

class NoticeActions {
  NoticeActions(this.db, this.service);
  final AppDatabase db;
  final NoticeService service;
  bool sending = false;
  Timer? _retry;
  bool _disposed = false;
  void dispose() {
    _disposed = true;
    _retry?.cancel();
  }

  Future<List<Json>> _pending() async =>
      (jsonDecode(await db.readSetting(_queue) ?? '[]') as List).cast<Json>();

  void register(ActionRegistry actions) {
    actions
      ..register(
        AppAction<({String hash, String text}), Object?>(
          name: 'edital.analyze',
          validate: (_) => const [],
          execute: (r) async =>
              ActionSuccess(await service.analyze(r.hash, r.text)),
        ),
      )
      ..register(
        AppAction<Report, bool>(
          name: 'edital.report',
          validate: (r) => [
            if (!validHash(r.hash) ||
                r.comment.length > 500 ||
                r.fields.isEmpty ||
                r.fields.length > reportFields.length ||
                !r.fields.every(reportFields.contains))
              const ValidationIssue(
                code: 'invalid',
                message:
                    'Marque os campos incorretos e use até 500 caracteres.',
              ),
          ],
          execute: (r) async {
            await db.transaction(() async {
              final pending = await _pending();
              pending.add({
                'hash': r.hash,
                'campos': r.fields,
                'comentario': cleanText(r.comment),
              });
              await db.saveSetting(_queue, jsonEncode(pending));
            });
            unawaited(actions.run('edital.flush', true));
            return const ActionSuccess(true);
          },
        ),
      )
      ..register(
        AppAction<bool, bool>(
          name: 'edital.flush',
          validate: (_) => const [],
          execute: (_) async {
            if (sending) return const ActionSuccess(false);
            _retry?.cancel();
            sending = true;
            try {
              while (true) {
                final rows = await _pending();
                if (rows.isEmpty) break;
                await service.send(rows.first);
                await db.transaction(() async {
                  final latest = await _pending();
                  latest.removeAt(0);
                  await db.saveSetting(_queue, jsonEncode(latest));
                });
              }
              return const ActionSuccess(true);
            } on Exception {
              if (!_disposed &&
                  service._baseUrl.isNotEmpty &&
                  service._publishableKey.isNotEmpty) {
                _retry = Timer(
                  const Duration(minutes: 5),
                  () => unawaited(actions.run('edital.flush', true)),
                );
              }
              rethrow;
            } finally {
              sending = false;
            }
          },
        ),
      );
  }
}
