/// Limpeza e checagem de texto livre digitado pelo usuário.
///
/// O texto é sempre tratado como dado (o Flutter não interpreta HTML e o
/// Drift grava com parâmetros), mas mesmo assim tiramos caracteres de
/// controle e marcação para não guardar lixo que depois vá para a nuvem.
library;

final _control = RegExp(
  '[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u2028-\u202E\u2066-\u2069\uFEFF]',
);
final _markup = RegExp(r'[<>{}\[\]\\`|^~$]');
final _spaces = RegExp(r'\s+');
final _letter = RegExp('[A-Za-z\u00C0-\u00D6\u00D8-\u00F6\u00F8-\u00FF]');

/// Respostas que não são nome de nada (o usuário respondeu outra pergunta).
const _filler = {
  'sim',
  'nao',
  'não',
  's',
  'n',
  'ok',
  'teste',
  'test',
  'asdf',
  'qualquer',
  'nenhum',
  'nenhuma',
  'nada',
  'sei la',
  'sei lá',
  'nao sei',
  'não sei',
  'xxx',
  'aaa',
  'abc',
  '123',
  'null',
  'undefined',
};

/// Remove controle, colapsa espaços e apara as pontas.
String cleanText(String raw) =>
    raw.replaceAll(_spaces, ' ').replaceAll(_control, '').trim();

/// Motivo da recusa de um nome (concurso, cargo, banca, matéria), ou `null`.
String? nameProblem(
  String raw, {
  required String what,
  int min = 2,
  int max = 120,
}) {
  final text = cleanText(raw);
  if (text.isEmpty) return 'Informe $what.';
  if (text.length < min) return 'Nome muito curto.';
  if (text.length > max) return 'Nome muito longo.';
  if (_markup.hasMatch(text)) {
    return 'Use só letras, números e pontuação simples.';
  }
  if (!_letter.hasMatch(text)) return 'O nome precisa ter letras.';
  if (_filler.contains(text.toLowerCase())) {
    return 'Isso não parece um nome válido.';
  }
  if (RegExp(r'(.)\1{4,}').hasMatch(text)) {
    return 'Isso não parece um nome válido.';
  }
  return null;
}
