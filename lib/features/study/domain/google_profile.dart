import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../account/domain/account.dart';
import 'session.dart';

/// Copia nome e foto da conta para o perfil do aparelho.
///
/// Sem [force], só preenche o que o usuário ainda não personalizou.
/// Retorna `false` se a conta não tem nada para copiar.
Future<bool> adoptAccountProfile(
  Session session,
  Account account, {
  bool force = false,
  Future<Uint8List?> Function(String url)? download,
}) async {
  final name = account.name;
  final url = account.photoUrl;
  if (account.email == null || (name == null && url == null)) return false;
  final shouldDownload = url != null && (force || session.avatar == null);
  if (!shouldDownload && (name == null || !force && session.hasOwnName)) {
    return false;
  }
  final photo = shouldDownload ? await (download ?? _download)(url) : null;
  final useName = name != null && (force || !session.hasOwnName);
  final usePhoto = photo != null && (force || session.avatar == null);
  if (!useName && !usePhoto) return false;
  session.profile(
    useName ? name : session.name,
    usePhoto ? photo : session.avatar,
  );
  return true;
}

Future<Uint8List?> _download(String url) async {
  try {
    // Pede uma versão 256 px da foto do Google em vez da miniatura.
    final uri = Uri.parse(url.replaceFirst(RegExp(r'=s\d+-c$'), '=s256-c'));
    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    final ok =
        response.statusCode == 200 &&
        (response.headers['content-type'] ?? '').startsWith('image/') &&
        response.bodyBytes.length <= 2 * 1024 * 1024;
    return ok ? response.bodyBytes : null;
  } on Exception {
    return null;
  }
}
